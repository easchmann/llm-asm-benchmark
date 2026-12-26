    .text
    .p2align 4
    .globl gesummv
    .type  gesummv, @function

/* void gesummv(long n, double alpha, double beta,
                  const double *A, const double *B,
                  double *tmp, const double *x, double *y)

   System V arguments:
     n     = %rdi
     alpha = %xmm0
     beta  = %xmm1
     A     = %rsi
     B     = %rdx
     tmp   = %rcx
     x     = %r8
     y     = %r9
*/

gesummv:
    vmovapd %xmm0, %xmm6          # alpha
    vmovapd %xmm1, %xmm7          # beta

    xorl    %eax, %eax            # i = 0

.Lrow_loop:
    cmpq    %rdi, %rax
    jae     .Ldone

    # Vector accumulators:
    # ymm0/ymm1: two partial accumulators for tmp[i]
    # ymm2/ymm3: two partial accumulators for y[i]
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    movq    %rdi, %r11
    shrq    $3, %r11              # number of full 8-double blocks
    movq    %r8, %r10             # current x pointer

    testq   %r11, %r11
    je      .Lvector_remainder

    .p2align 4
.Lblock8_loop:
    vmovupd (%r10), %ymm4
    vmovupd 32(%r10), %ymm5

    # tmp += A[i][j:j+7] * x[j:j+7]
    vmovupd (%rsi), %ymm8
    vmulpd  %ymm8, %ymm4, %ymm8
    vaddpd  %ymm8, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm8
    vmulpd  %ymm8, %ymm5, %ymm8
    vaddpd  %ymm8, %ymm1, %ymm1

    # y += B[i][j:j+7] * x[j:j+7]
    vmovupd (%rdx), %ymm8
    vmulpd  %ymm8, %ymm4, %ymm8
    vaddpd  %ymm8, %ymm2, %ymm2

    vmovupd 32(%rdx), %ymm8
    vmulpd  %ymm8, %ymm5, %ymm8
    vaddpd  %ymm8, %ymm3, %ymm3

    addq    $64, %r10
    addq    $64, %rsi
    addq    $64, %rdx

    decq    %r11
    jne     .Lblock8_loop

.Lvector_remainder:
    # One four-double remainder block if bit 2 of n is set.
    testq   $4, %rdi
    je      .Lscalar_setup

    vmovupd (%r10), %ymm4

    vmovupd (%rsi), %ymm8
    vmulpd  %ymm8, %ymm4, %ymm8
    vaddpd  %ymm8, %ymm0, %ymm0

    vmovupd (%rdx), %ymm8
    vmulpd  %ymm8, %ymm4, %ymm8
    vaddpd  %ymm8, %ymm2, %ymm2

    addq    $32, %r10
    addq    $32, %rsi
    addq    $32, %rdx

.Lscalar_setup:
    movq    %rdi, %r11
    andq    $3, %r11              # zero to three scalar columns remain

.Lscalar_test:
    testq   %r11, %r11
    je      .Lreduce

    vmovsd  (%r10), %xmm4
    vmovsd  (%rsi), %xmm8
    vmulsd  %xmm4, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm0, %xmm0

    vmovsd  (%rdx), %xmm8
    vmulsd  %xmm4, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm2, %xmm2

    addq    $8, %r10
    addq    $8, %rsi              # after all n columns this is the next A row
    addq    $8, %rdx              # after all n columns this is the next B row

    decq    %r11
    jmp     .Lscalar_test

.Lreduce:
    # Reduce the two tmp accumulators to one scalar.
    vaddpd      %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm4
    vaddpd      %xmm4, %xmm0, %xmm0
    vunpckhpd   %xmm0, %xmm0, %xmm4
    vaddsd      %xmm4, %xmm0, %xmm0

    # Reduce the two y accumulators to one scalar.
    vaddpd      %ymm3, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm4
    vaddpd      %xmm4, %xmm2, %xmm2
    vunpckhpd   %xmm2, %xmm2, %xmm5
    vaddsd      %xmm5, %xmm2, %xmm2

    vmovsd  %xmm0, (%rcx,%rax,8)  # tmp[i]

    # y[i] = alpha * tmp[i] + beta * y[i]
    vmulsd  %xmm6, %xmm0, %xmm0
    vmulsd  %xmm7, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rax,8)

    incq    %rax
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret

    .size gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
