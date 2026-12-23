    .text
    .globl gesummv
    .type gesummv, @function

# void gesummv(long n, double alpha, double beta, const double *A, const double *B,
#              double *tmp, const double *x, double *y)
# System V AMD64: rdi=n, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y, xmm0=alpha, xmm1=beta

gesummv:
    # Handle n <= 0 (though spec says n >= 1)
    testq   %rdi, %rdi
    jle     .Ldone

    # rax = n & -4  (number of columns processed by 4-wide vector loop)
    movq    %rdi, %rax
    andq    $-4, %rax

    # r10 = i (row index)
    xorq    %r10, %r10

    # Save callee-saved rbx for row stride, then set rbx = 8*n
    pushq   %rbx
    movq    %rdi, %rbx
    shlq    $3, %rbx                # rbx = 8 * n (bytes per row)

.Lrow_loop:
    # while i < n
    cmpq    %r10, %rdi
    jle     .Ldone_pop

    # Zero accumulators: ymm2 for A, ymm3 for B
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    # Vector part: j = 0; while j < rax, step 4
    xorq    %r11, %r11
    cmpq    %rax, %r11
    jge     .Lscalar_part

.Lvector_loop:
    # Load x[j..j+3]
    vmovupd (%r8, %r11, 8), %ymm4

    # A[i][j..j+3] * x[j..j+3] -> add to ymm2
    vmovupd (%rsi, %r11, 8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # B[i][j..j+3] * x[j..j+3] -> add to ymm3
    vmovupd (%rdx, %r11, 8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $4, %r11
    cmpq    %rax, %r11
    jl      .Lvector_loop

.Lscalar_part:
    # Reduce ymm2 (A-sum) to scalar in xmm2[0]
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vmovhlps %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    # Reduce ymm3 (B-sum) to scalar in xmm3[0]
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vmovhlps %xmm3, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

    # Scalar tail: while j < n
    cmpq    %r11, %rdi
    jle     .Lstore

.Lscalar_tail_loop:
    vmovsd  (%r8, %r11, 8), %xmm4
    vmovsd  (%rsi, %r11, 8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    vmovsd  (%rdx, %r11, 8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    incq    %r11
    cmpq    %r11, %rdi
    jg      .Lscalar_tail_loop

.Lstore:
    # tmp[i] = A-sum
    vmovsd  %xmm2, (%rcx, %r10, 8)

    # y[i] = alpha*A-sum + beta*B-sum
    # Use xmm4 for alpha*A-sum, xmm5 for beta*B-sum
    vmovapd %xmm2, %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    vmovapd %xmm3, %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9, %r10, 8)

    # Advance row pointers by 8*n bytes
    addq    %rbx, %rsi
    addq    %rbx, %rdx

    incq    %r10
    cmpq    %r10, %rdi
    jg      .Lrow_loop

    # Done
    popq    %rbx
    vzeroupper
.Ldone:
    ret

.Ldone_pop:
    popq    %rbx
    vzeroupper
    ret

.size gesummv, .-gesummv
