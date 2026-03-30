#!/bin/bash
# BUAA Portal 认证脚本（完整实现：xTEA + SHA1 + HMAC-MD5）
# 用法: buaa-login.sh -u 学号 -p 密码

while getopts "u:p:" opt; do
  case $opt in
    u) USERNAME="$OPTARG" ;;
    p) PASSWORD="$OPTARG" ;;
  esac
done

if [ -z "$USERNAME" ] || [ -z "$PASSWORD" ]; then
  echo "usage: buaa-login.sh -u username -p password"
  exit 1
fi

GW="https://gw.buaa.edu.cn"
UA="Mozilla/5.0 (Linux; OpenWrt) AppleWebKit/537.36"
COOKIEFILE=$(mktemp)
TIMESTAMP=$(date +%s%3N)

###########################
# xTEA 工具函数（原样移植自 SincereXIA/buaa-auth）
###########################

function str2ascii() {
  s=$1
  if [ "$s" == '"' ]; then
    ascii="34"
  else
    ascii=$(printf "%d" "'$s")
  fi
  return $((ascii))
}

function ascii2str() {
  printf '\\x%x' $1
}

function floor() {
  result=$(echo $1 | cut -f1 -d".")
  return $((result))
}

function sl() {
  result=$(($1<<$2))
  if [ "$result" -gt "2147483647" ]; then
    result=$((result&4294967295|18446744069414584320))
  fi
  echo $result
}

function sr() {
  echo $((($1&4294967295)>>$2))
}

function xor() {
  result=$((($1^$2)&4294967295))
  if [ "$result" -gt "2147483647" ]; then
    result=$((result|18446744069414584320))
  fi
  echo $result
}

function add() {
  result=$((($1+$2)&4294967295))
  if [ "$result" -gt "2147483647" ]; then
    result=$((result|18446744069414584320))
  fi
  echo $result
}

function s_func() {
  a=$1; b=$2; c=${#a}
  v=()
  aa=($(echo $a | grep -o .))
  for ((i=0;i<c;i+=4)); do
    idx=$((i>>2))
    str2ascii ${aa[i]};         item1=$?
    str2ascii ${aa[((i+1))]};   item2=$(($?*256))
    str2ascii ${aa[((i+2))]};   item3=$(($?*65536))
    str2ascii ${aa[((i+3))]};   item4=$(($?*16777216))
    v[idx]=$((item1|item2|item3|item4))
  done
  [ "$b" == "1" ] && v[${#v[@]}]=$c
  v=$(IFS=" "; echo "${v[*]}")
  echo $v
}

function xEncode() {
  str=$1; key=$2
  [ "$str" == "" ] && echo "" && return
  v=($(s_func "$str" "1"))
  k=($(s_func "$key" "0"))
  while [ ${#k[@]} -lt 4 ]; do k[${#k[@]}]=0; done
  n=$((${#v[@]}-1))
  z=${v[$n]}; y=${v[0]}; c=-1640531527
  floor $((6+52/(n+1))); q=$?
  d=0
  for ((;q>0;q-=1)); do
    d=$(add $d $c)
    e=$((d>>2&3))
    for ((p=0;p<n;p+=1)); do
      y=${v[$((p+1))]}
      t1=$(sr $z 5); t2=$(sl $y 2); m=$(xor $t1 $t2)
      t1=$(sr $y 3); t2=$(sl $z 4); t1=$(xor $t1 $t2); t2=$(xor $d $y); t=$(xor $t1 $t2)
      m=$((m+t))
      idx=$(xor $((p&3)) $e); t2=$(xor ${k[$idx]} $z); m=$((m+t2))
      v[$p]=$(add ${v[$p]} $m); z=${v[$p]}
    done
    y=${v[0]}
    t1=$(sr $z 5); t2=$(sl $y 2); m=$(xor $t1 $t2)
    t1=$(sr $y 3); t2=$(sl $z 4); t1=$(xor $t1 $t2); t2=$(xor $d $y); t=$(xor $t1 $t2)
    m=$((m+t))
    idx=$(xor $((p&3)) $e); t2=$(xor ${k[$idx]} $z); m=$((m+t2))
    v[$n]=$(add ${v[$n]} $m); z=${v[$n]}
  done
  v=$(IFS=" "; echo "${v[*]}")
  echo $v
}

function l_func() {
  a=($(xEncode "$1" "$2"))
  d=${#a[@]}
  for ((i=0;i<d;i+=1)); do
    s1=$(ascii2str $((${a[$i]}&255)))
    s2=$(ascii2str $((${a[$i]}>>8&255)))
    s3=$(ascii2str $((${a[$i]}>>16&255)))
    s4=$(ascii2str $((${a[$i]}>>24&255)))
    a[$i]=${s1}${s2}${s3}${s4}
  done
  result=$(IFS=""; echo "${a[*]}")
  echo $result
}

###########################
# 主流程
###########################

# Step 1: 获取 AC_ID
INDEX=$(curl -k -s -c $COOKIEFILE --noproxy '*' \
  -H "User-Agent: $UA" \
  "${GW}/index_1.html?ad_check=1" 2>/dev/null)
AC_ID=${INDEX#*ac_id=}
AC_ID=${AC_ID%%&*}
# 验证是纯数字，否则用默认值 76
echo "$AC_ID" | grep -qE '^[0-9]+$' || AC_ID=76

# Step 2: 获取 challenge
RESULT=$(curl -k -s -b $COOKIEFILE --noproxy '*' \
  -H "User-Agent: $UA" \
  "${GW}/cgi-bin/get_challenge?callback=cb&username=${USERNAME}&ip=&_=${TIMESTAMP}" 2>/dev/null)

CHALLENGE=$(echo "$RESULT" | cut -d '"' -f4)
CLIENTIP=$(echo "$RESULT" | cut -d '"' -f8)

if [ -z "$CHALLENGE" ]; then
  echo "ERROR: 获取 challenge 失败，响应: $RESULT"
  rm -f $COOKIEFILE
  exit 1
fi

# Step 3: HMAC-MD5 加密密码
ENCRYPT_PWD=$(echo -n "$PASSWORD" | openssl md5 -hmac "$CHALLENGE" 2>/dev/null)
ENCRYPT_PWD=${ENCRYPT_PWD#*= }   # 兼容 "(stdin)= hash" 和直接输出 hash 两种格式

# Step 4: xTEA 加密 info
INFO='{"username":"'$USERNAME'","password":"'$PASSWORD'","ip":"'$CLIENTIP'","acid":"'$AC_ID'","enc_ver":"srun_bx1"}'
ENCRYPT_INFO=$(l_func "$INFO" "$CHALLENGE")
ENCRYPT_INFO=$(echo -ne "$ENCRYPT_INFO" | openssl enc -base64 -A \
  | tr "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/" \
       "LVoJPiCN2R8G90yg+hmFHuacZ1OWMnrsSTXkYpUq/3dlbfKwv6xztjI7DeBE45QA")

# Step 5: SHA1 checksum
CHKSTR="${CHALLENGE}${USERNAME}${CHALLENGE}${ENCRYPT_PWD}${CHALLENGE}${AC_ID}${CHALLENGE}${CLIENTIP}${CHALLENGE}200${CHALLENGE}1${CHALLENGE}{SRBX1}${ENCRYPT_INFO}"
CHKSUM=$(echo -n "$CHKSTR" | openssl dgst -sha1)
CHKSUM=${CHKSUM#*= }

# Step 6: URL 编码 info
URL_INFO=$(echo -n "$ENCRYPT_INFO" | sed "s/\//%2F/g" | sed "s/=/%3D/g" | sed "s/+/%2B/g")

# Step 7: 提交登录
RESULT=$(curl -k -s -b $COOKIEFILE --noproxy '*' \
  -H "User-Agent: $UA" \
  "${GW}/cgi-bin/srun_portal?callback=cb&action=login&username=${USERNAME}&password=%7BMD5%7D${ENCRYPT_PWD}&ac_id=${AC_ID}&ip=${CLIENTIP}&chksum=${CHKSUM}&info=%7BSRBX1%7D${URL_INFO}&n=200&type=1&os=Linux&name=Linux&double_stack=0&_=${TIMESTAMP}" 2>/dev/null)

rm -f $COOKIEFILE
echo "$RESULT"
