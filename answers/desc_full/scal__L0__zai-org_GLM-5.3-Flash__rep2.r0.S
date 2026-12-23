# void scal(long n, double a, double *x)
# x[i] = a * x[i] for i in [0, n)
#
# System V AMD64 ABI:
#   rdi  = n
#   xmm0 = a (double in low 64 bits)
#   rsi  = x
#
# Strategy:
#   - Broadcast a across a YMM register (AVX2 vbroadcastsd).
#   - Process 4 doubles per iteration with 256-bit AVX ops (unaligned OK).
#   - Handle any remainder (n % 4) scalars with vmulsd/vmovsd.

    .text
    .globl scal
    .type scal, @function
scal:
    # rax = n rounded down to a multiple of 4 (vector element count)
    movq    %rdi, %rax
    andq    $-4, %rax
    movq    %rax, %rcx              # rcx = vector element count

    # rdx = x + (vector element count) -> start of scalar tail
    leaq    (%rsi,%rcx,8), %rdx

    # rdi = remaining tail count (0..3)
    subq    %rcx, %rdi

    # ymm0 = { a, a, a, a }
    vbroadcastsd %xmm0, %ymm0

    # Vector loop: 4 doubles per iteration
    testq   %rax, %rax
    jz      .Ltail
.Lvecloop:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq    $32, %rsi
    subq    $4, %rax
    jnz     .Lvecloop

.Ltail:
    # Scalar loop for the remaining 0..3 elements
    testq   %rdi, %rdi
    jz      .Ldone
.Ltailloop:
    vmulsd  (%rdx), %xmm0, %xmm1
    vmovsd  %xmm1, (%rdx)
    addq    $8, %rdx
    decq    %rdi
    jnz     .Ltailloop

.Ldone:
    vzeroupper
    ret
    .size scal, .-scal
    .section .note.GNU-stack,"",@progbits
