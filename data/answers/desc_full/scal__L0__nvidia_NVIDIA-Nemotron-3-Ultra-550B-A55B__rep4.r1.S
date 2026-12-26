.section .text
.globl scal
.type scal, @function

scal:
    # rdi = n (number of elements)
    # xmm0 = a (scalar)
    # rsi = x (pointer to array)

    # Broadcast scalar 'a' to all lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # Compute vector count (n / 4) and remainder (n % 4)
    mov %rdi, %rax
    shr $2, %rax          # rax = n / 4
    and $3, %rdi          # rdi = n % 4 (remainder)

    # Vectorized loop: process 4 doubles per iteration (AVX2 256-bit)
    test %rax, %rax
    jz 2f                 # Skip vector loop if count == 0, jump to scalar remainder

    .p2align 4
1:  vmovupd (%rsi), %ymm1      # Load 4 doubles (unaligned)
    vmulpd %ymm0, %ymm1, %ymm1 # Multiply by scalar
    vmovupd %ymm1, (%rsi)      # Store back
    add $32, %rsi              # Advance pointer by 4*8 = 32 bytes
    dec %rax
    jnz 1b

    # Scalar remainder loop (0-3 elements)
2:  test %rdi, %rdi
    jz 3f
    movsd (%rsi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi)
    add $8, %rsi
    dec %rdi
    jnz 2b

3:  vzeroupper               # Clear upper halves of YMM registers
    ret

.size scal, .-scal
