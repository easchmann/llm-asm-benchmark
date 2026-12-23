.section .text
.globl scal
.type scal, @function
.p2align 4
scal:
    # Arguments:
    #   rdi = n (long)
    #   xmm0 = a (double)
    #   rsi = x (double*)

    # Broadcast scalar a to all lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # Compute vector loop count (n / 4)
    mov %rdi, %rcx
    shr $2, %rcx              # rcx = n / 4
    test %rcx, %rcx
    jz 1f                     # skip vector loop if n < 4

    .p2align 4
0:  # Vector loop: process 4 doubles per iteration
    vmovupd (%rsi), %ymm1     # load 4 doubles (unaligned)
    vmulpd %ymm0, %ymm1, %ymm1  # multiply by a
    vmovupd %ymm1, (%rsi)     # store 4 doubles (unaligned)
    add $32, %rsi             # advance pointer by 4*8 = 32 bytes
    dec %rcx
    jnz 0b

1:  # Scalar remainder loop (n % 4 elements)
    mov %rdi, %rcx
    and $3, %rcx              # rcx = n % 4
    test %rcx, %rcx
    jz 3f

    .p2align 4
2:  # Process one double
    vmovsd (%rsi), %xmm1      # load double
    vmulsd %xmm0, %xmm1, %xmm1  # multiply by a (xmm0 still holds original a)
    vmovsd %xmm1, (%rsi)      # store double
    add $8, %rsi              # advance pointer by 8 bytes
    dec %rcx
    jnz 2b

3:
    ret
.size scal, .-scal
