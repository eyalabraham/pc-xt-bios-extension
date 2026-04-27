echo "Checksum byte:"
od -v -t u1 -An $1 | awk '{for(i=1;i<=NF;i++) sum+=$i} END {printf "0x%02x\n", (256 - (sum % 256)) % 256}'