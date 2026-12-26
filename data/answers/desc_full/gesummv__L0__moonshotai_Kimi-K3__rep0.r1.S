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
     A     = %rsi     (walked across the matrix)
     B     = %rdx     (walked across the matrix)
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
    #   ymm0/ymm1: partial lane sums for tmp[i]
    #   ymm2/ymm3: partial lane sums for y[i]
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    movq    %r8, %r10             # x cursor (reset for every row)
    movq    %rdi, %r11
    shrq    $3, %r11              # number of full 8-double blocks
    testq   %r11, %r11
    je      .Lrem4

    .p2align 4
.Lblock8:
    vmovupd (%r10), %ymm4         # x[j:j+3]
    vmovupd 32(%r10), %ymm5       # x[j+4:j+7]

    vmovupd (%rsi), %ymm8
    vmulpd  %ymm8, %ymm4, %ymm8
    vaddpd  %ymm8, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm8
    vmulpd  %ymm8, %ymm5, %ymm8
    vaddpd  %ymm8, %ymm1, %ymm1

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
    jne     .Lblock8

.Lrem4:
    # Optional one 4-double remainder block (bit 2 of n).
    testq   $4, %rdi
    je      .Lreduce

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

.Lreduce:
    # IMPORTANT: reduce the vector accumulators BEFORE the scalar
    # tail loop.  A VEX.128 scalar write to xmm0/xmm2 zeroes bits
    # 255:128 of ymm0/ymm2 and would destroy live lane sums.

    # ymm0 + ymm1 -> scalar in xmm0 lane 0
    vaddpd      %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm4
    vaddpd      %xmm4, %xmm0, %xmm0
    vunpckhpd   %xmm0, %xmm0, %xmm4
    vaddsd      %xmm4, %xmm0, %xmm0

    # ymm2 + ymm3 -> scalar in xmm2 lane 0
    vaddpd      %ymm3, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm4
    vaddpd      %xmm4, %xmm2, %xmm2
    vunpckhpd   %xmm2, %xmm2, %xmm4
    vaddsd      %xmm4, %xmm2, %xmm2

    movq    %rdi, %r11
    andq    $3, %r11              # zero to three scalar columns left

.Lscalar:
    testq   %r11, %r11
    je      .Lstore

    vmovsd  (%r10), %xmm4
    vmovsd  (%rsi), %xmm8
    vmulsd  %xmm4, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm0, %xmm0

    vmovsd  (%rdx), %xmm8
    vmulsd  %xmm4, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm2, %xmm2

    addq    $8, %r10
    addq    $8, %rsi              # after n columns this is next A row
    addq    $8, %rdx              # after n columns this is next B row

    decq    %r11
    jmp     .Lscalar

.Lstore:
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
