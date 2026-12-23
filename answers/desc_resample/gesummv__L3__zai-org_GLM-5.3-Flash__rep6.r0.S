# void gesummv(long n, double alpha, double beta, const double *A,
#               const double *B, double *tmp, const double *x, double *y)
#
# Computes: y[i] = alpha * sum_j A[i][j]*x[j] + beta * sum_j B[i][j]*x[j]
# for i = 0..n-1, with row-major A and B.
#
# System V AMD64 argument mapping:
#   rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B,
#   rcx = tmp (not needed, reused as scratch), r8 = x, r9 = y
#
# Note: tmp is permitted but not required; the per-row dot products are
# accumulated directly in vector registers, so tmp is left untouched.

    .text
    .globl  gesummv
    .type   gesummv, @function
gesummv:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    vzeroupper

    movq    %rdi, %rbx              # rbx = n
    movq    %rsi, %r12              # r12 = A (base)
    movq    %rdx, %r13              # r13 = B (base)
    movq    %r8,  %r14              # r14 = x (base)
    xorl    %ebp, %ebp              # i = 0
    movq    %r12, %r10              # r10 = running pointer into row of A
    movq    %r13, %r11              # r11 = running pointer into row of B

.Lrow_loop:
    # Accumulators for this row: xmm2 = dot(A_row, x), xmm3 = dot(B_row, x)
    vpxor   %xmm2, %xmm2, %xmm2
    vpxor   %xmm3, %xmm3, %xmm3
    xorl    %eax, %eax              # j = 0 (element index; also x addressing)
    movq    %rbx, %rcx
    andq    $-4, %rcx               # rcx = n & ~3 : vector-loop limit

.Lvec:
    cmpq    %rcx, %rax
    jae     .Ltail
    vmovupd (%r14,%rax,8), %xmm4    # x[j..j+3]
    vmovupd (%r10), %xmm5           # A[i][j..j+3]
    vmulpd  %xmm4, %xmm5, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vmovupd (%r11), %xmm5           # B[i][j..j+3]
    vmulpd  %xmm4, %xmm5, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3
    addq    $4, %rax
    addq    $32, %r10
    addq    $32, %r11
    jmp     .Lvec

.Ltail:
    cmpq    %rbx, %rax
    jae     .Lreduce
    vmovsd  (%r14,%rax,8), %xmm4    # x[j]
    vmovsd  (%r10), %xmm5           # A[i][j]
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    vmovsd  (%r11), %xmm5           # B[i][j]
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3
    incq    %rax
    addq    $8, %r10
    addq    $8, %r11
    jmp     .Ltail

.Lreduce:
    # Horizontal reduction of 2-lane accumulators
    vunpckhpd %xmm2, %xmm2, %xmm6   # xmm6 = high half of xmm2
    vaddsd  %xmm6, %xmm2, %xmm2
    vunpckhpd %xmm3, %xmm3, %xmm6   # xmm6 = high half of xmm3
    vaddsd  %xmm6, %xmm3, %xmm3

    # y[i] = alpha*dotA + beta*dotB
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9)

    # Next row. r10/r11 already point exactly at the start of the next
    # row (they advanced by 8*n bytes over the course of this row).
    incq    %rbp
    cmpq    %rbx, %rbp
    jb      .Lrow_loop

    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   gesummv, .-gesummv
