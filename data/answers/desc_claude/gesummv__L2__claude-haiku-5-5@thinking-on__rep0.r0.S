# gesummv: y = alpha*A*x + beta*B*x
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# SysV register mapping on entry:
#   rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B,
#   rcx = tmp, r8 = x, r9 = y
#
# Uses AVX (VEX-encoded SSE/AVX ops only, no FMA, no AVX-512).

    .text
    .globl gesummv
    .type  gesummv, @function

gesummv:
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              # r12 = n
    testq   %r12, %r12
    jle     .Lfinish                # n <= 0: nothing to do

    leaq    (,%r12,8), %r11         # r11 = row stride in bytes (n*8)
    xorq    %r13, %r13              # r13 = i = 0
    movq    %rsi, %r14              # r14 = A row pointer (&A[i*n])
    movq    %rdx, %r15              # r15 = B row pointer (&B[i*n])

    movq    %r12, %r10
    andq    $-4, %r10               # r10 = n rounded down to multiple of 4

.Lrow:
    vxorpd  %ymm2, %ymm2, %ymm2     # accA (4 lanes)
    vxorpd  %ymm3, %ymm3, %ymm3     # accB (4 lanes)
    xorq    %rax, %rax              # rax = j = 0

    # Vector loop: process 4 columns per iteration
.Lvec:
    cmpq    %r10, %rax
    jge     .Lvecdone
    vmovupd (%r8,%rax,8), %ymm4     # x[j..j+3]
    vmulpd  (%r14,%rax,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  (%r15,%rax,8), %ymm4, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3
    addq    $4, %rax
    jmp     .Lvec
.Lvecdone:

    # Horizontal reduction of accA and accB into lane 0 of xmm2 / xmm3
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

    vextractf128 $1, %ymm3, %xmm6
    vaddpd  %xmm6, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3

    # Scalar tail for remaining columns
.Ltail:
    cmpq    %r12, %rax
    jge     .Ltaildone
    vmovsd  (%r8,%rax,8), %xmm4
    vmulsd  (%r14,%rax,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    vmulsd  (%r15,%rax,8), %xmm4, %xmm6
    vaddsd  %xmm6, %xmm3, %xmm3
    incq    %rax
    jmp     .Ltail
.Ltaildone:

    # tmp[i] = (A x)[i]
    vmovsd  %xmm2, (%rcx,%r13,8)

    # y[i] = alpha * (A x)[i] + beta * (B x)[i]
    vmulsd  %xmm2, %xmm0, %xmm2
    vmulsd  %xmm3, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r13,8)

    # Advance to next row
    addq    %r11, %r14
    addq    %r11, %r15
    incq    %r13
    cmpq    %r12, %r13
    jl      .Lrow

.Lfinish:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

    .size gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
