.text
.globl scal
.type scal, @function
scal:
    # RDI = n (long)
    # XMM0 = a (double)
    # RSI = x (double *)

    vbroadcastsd %xmm0, %ymm0       # broadcast a to all 4 lanes of YMM0

    mov %rdi, %rax
    shr $2, %rax                    # rax = n / 4 (number of 4-element vectors)
    jz 1f                           # if zero, skip vector loop

    .p2align 4
10:                                 # vector loop (process 4 doubles per iteration)
    vmovupd (%rsi), %ymm1           # load 4 doubles (unaligned)
    vmulpd %ymm0, %ymm1, %ymm1      # ymm1 = ymm1 * ymm0
    vmovupd %ymm1, (%rsi)           # store 4 doubles
    add $32, %rsi                   # advance pointer by 4*8 = 32 bytes
    dec %rax
    jnz 10b

1:                                  # handle remainder (n % 4)
    and $3, %rdi                    # rdi = n % 4
    jz 2f                           # if zero, done
    mov %rdi, %rcx                  # rcx = remainder count (1, 2, or 3)

20:                                 # scalar loop for remainder
    movsd (%rsi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi)
    add $8, %rsi
    dec %rcx
    jnz 20b

2:
    ret

.size scal, .-scal
