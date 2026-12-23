    .text
    .globl  gesummv
    .type   gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# System V argument mapping:
#   rdi = n
#   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
#   xmm0 = alpha, xmm1 = beta
#
# Clobbers only caller-saved registers; no stack usage.

gesummv:
    movq    %rsi, %r10              # r10 = pointer to current row of A
    movq    %rdx, %r11              # r11 = pointer to current row of B
    movq    %rdi, %rdx
    andq    $-4, %rdx               # rdx = n rounded down to a multiple of 4
    xorl    %eax, %eax              # rax = i = 0

.Lrow:
    xorl    %esi, %esi              # rsi = j = 0
    vxorpd  %ymm2, %ymm2, %ymm2     # accumulated partial sums for A row
    vxorpd  %ymm3, %ymm3, %ymm3     # accumulated partial sums for B row

    # Vectorized dot products: 4 doubles per iteration.
.Lvec:
    cmpq    %rdx, %rsi
    jae     .Lvec_done
    vmovupd (%r10,%rsi,8), %ymm4
    vmulpd  (%r8,%rsi,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    vmovupd (%r11,%rsi,8), %ymm5
    vmulpd  (%r8,%rsi,8), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    addq    $4, %rsi
    jmp     .Lvec
.Lvec_done:

    # Horizontal reduction: ymm2 -> low double of xmm2 (sumA),
    #                       ymm3 -> low double of xmm3 (sumB).
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    # Scalar tail for the remaining n % 4 columns.
.Ltail:
    cmpq    %rdi, %rsi
    jae     .Lcombine
    vmovsd  (%r10,%rsi,8), %xmm4
    vmulsd  (%r8,%rsi,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  (%r11,%rsi,8), %xmm5
    vmulsd  (%r8,%rsi,8), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3
    addq    $1, %rsi
    jmp     .Ltail
.Lcombine:

    # tmp[i] = sumA
    # y[i]   = alpha * sumA + beta * sumB
    vmovsd  %xmm2, (%rcx,%rax,8)
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%rax,8)

    # Advance row pointers by n doubles and go to the next row.
    leaq    (%r10,%rdi,8), %r10
    leaq    (%r11,%rdi,8), %r11
    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Lrow

    vzeroupper
    ret
    .size   gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
