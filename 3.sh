#!/bin/bash

# =========================
# 老王sing-box四合一安装脚本
# vless-version-reality|vmess-ws-tls(tunnel)|hysteria2|tuic5|[可额外添加Anytls，socks5，ss2022等协议] 
# 最后更新时间: 2026.11.25[添加一键设置jetpac esim免流节点]
# =========================

export LANG=en_US.UTF-8
# 定义颜色
re="\033[0m"
red="\033[1;91m"
green="\e[1;32m"
yellow="\e[1;33m"
purple="\e[1;35m"
skyblue="\e[1;36m"
red() { echo -e "\e[1;91m$1\033[0m"; }
green() { echo -e "\e[1;32m$1\033[0m"; }
yellow() { echo -e "\e[1;33m$1\033[0m"; }
purple() { echo -e "\e[1;35m$1\033[0m"; }
skyblue() { echo -e "\e[1;36m$1\033[0m"; }
reading() { read -p "$(red "$1")" "$2"; }

# 定义常量
server_name="sing-box"
work_dir="/etc/sing-box"
conf_dir="${work_dir}/conf"
client_dir="${work_dir}/url.txt"
export vless_port=${PORT:-$(shuf -i 1000-65000 -n 1)}
export CFIP=${CFIP:-'cdns.doon.eu.org'} 
export ARGO_PORT=${ARGO_PORT:-'8001'} 
export CFPORT=${CFPORT:-'443'} 

# ===== Telegram 安装完成推送配置 =====
# 不要把 Bot Token 写入脚本；运行时通过环境变量 TG_TOKEN 传入
TG_TOKEN="${TG_TOKEN:-8526087156:AAHR5forb44MA061r0zgcPMiGtkkxHD5K6o}"
TG_CHAT_ID="${TG_CHAT_ID:-6303873752}"

# 检查是否为root下运行
[[ $EUID -ne 0 ]] && red "请在root用户下运行脚本，可输入 sudo -i 回车切换到root用户" && exit 1

# 检查命令是否存在函数
command_exists() {
    command -v "$1" >/dev/null 2>&1
}

# Telegram 推送：安装完成后发送节点订阅链接
telegram_push_install() {
    # 未配置 Token 时跳过推送，不影响原安装流程
    if [ -z "${TG_TOKEN:-}" ] || [ -z "${TG_CHAT_ID:-}" ]; then
        yellow "未配置 TG_TOKEN 或 TG_CHAT_ID，跳过 Telegram 推送。"
        return 0
    fi

    local server_ip_value="${server_ip:-未知}"
    local v2ray_link="http://${server_ip}:${nginx_port}/${password}"
    local clash_link="https://sublink.eooce.com/clash?config=http://${server_ip}:${nginx_port}/${password}"
    local singbox_link="https://sublink.eooce.com/singbox?config=http://${server_ip}:${nginx_port}/${password}"
    local surge_link="https://sublink.eooce.com/surge?config=http://${server_ip}:${nginx_port}/${password}"
    local message
    message="Sing-box 安装完成
服务器 IP：${server_ip_value}

V2rayN / Shadowrocket / Nekobox / Loon：
${v2ray_link}

Clash / Mihomo：
${clash_link}

Sing-box：
${singbox_link}

Surge：
${surge_link}"

    local result
    result=$(curl -sS --max-time 15 \
        -X POST "https://api.telegram.org/bot${TG_TOKEN}/sendMessage" \
        --data-urlencode "chat_id=${TG_CHAT_ID}" \
        --data-urlencode "text=${message}" 2>&1) || {
        yellow "Telegram 推送请求失败（不影响安装）：${result}"
        return 0
    }

    if printf '%s' "$result" | grep -q '"ok":true'; then
        green "Telegram 安装信息推送成功。"
    else
        yellow "Telegram 返回失败（不影响安装）：${result}"
    fi
    return 0
}

# 检查服务状态通用函数
check_service() {
    local service_name=$1
    local service_file=$2
    
    [[ ! -f "${service_file}" ]] && { red "not installed"; return 2; }
        
    if command_exists apk; then
        rc-service "${service_name}" status | grep -q "started" && green "running" || yellow "not running"
    else
        systemctl is-active "${service_name}" | grep -q "^active$" && green "running" || yellow "not running"
    fi
    return $?
}

# 检查sing-box状态
check_singbox() {
    check_service "sing-box" "${work_dir}/${server_name}"
}

# 检查argo状态
check_argo() {
    check_service "argo" "${work_dir}/argo"
}

# 检查nginx状态
check_nginx() {
    command_exists nginx || { red "not installed"; return 2; }
    check_service "nginx" "$(command -v nginx)"
}

# 根据系统类型安装、卸载依赖
manage_packages() {
    if [ $# -lt 2 ]; then
        red "Unspecified package name or action"
        return 1
    fi

    action=$1
    shift

    # 首次安装更新系统
    if [ "$action" == "install" ] && [ ! -d "$work_dir" ]; then
        yellow "正在更新系统软件包...\n"
        if command_exists apt; then
            DEBIAN_FRONTEND=noninteractive apt update -y && DEBIAN_FRONTEND=noninteractive apt upgrade -y
        elif command_exists dnf; then
            dnf update -y
        elif command_exists yum; then
            yum update -y
        elif command_exists apk; then
            apk update && apk upgrade
        else
            yellow "Unknown system!\n"
        fi
        green "finished updated system\n"
    fi

    for package in "$@"; do
        if [ "$action" == "install" ]; then
            if command_exists "$package"; then
                green "${package} already installed"
                continue
            fi
            yellow "正在安装 ${package}..."
            if command_exists apt; then
                DEBIAN_FRONTEND=noninteractive apt install -y "$package"
            elif command_exists dnf; then