.section .text
.globl scal
.type scal, @function
scal:
    # RDI = n (long), XMM0 = a (double), RSI = x (double*)
    vbroadcastsd %xmm0, %ymm0        # Broadcast a to all 4 lanes of YMM0

    mov %rdi, %rax                   # Copy n to RAX
    shr $2, %rax                     # RAX = n / 4 (vector iterations)
    test %rax, %rax
    jz 2f                            # Skip vector loop if n < 4

    .p2align 4
1:  # Vector loop: process 4 doubles per iteration
    vmovupd (%rsi), %ymm1            # Load 4 doubles (unaligned)
    vmulpd %ymm0, %ymm1, %ymm1       # Multiply by a
    vmovupd %ymm1, (%rsi)            # Store result
    add $32, %rsi                    # Advance pointer by 32 bytes
    dec %rax
    jnz 1b

    vzeroupper                       # Avoid AVX-SSE transition penalty

2:  # Scalar remainder loop
    mov %rdi, %rcx
    and $3, %rcx                     # RCX = n % 4
    test %rcx, %rcx
    jz 4f

    .p2align 4
3:
    movsd (%rsi), %xmm1              # Load one double
    mulsd %xmm0, %xmm1               # Multiply by a
    movsd %xmm1, (%rsi)              # Store result
    add $8, %rsi                     # Advance pointer by 8 bytes
    dec %rcx
    jnz 3b

4:
    ret
.size scal, .-scal
