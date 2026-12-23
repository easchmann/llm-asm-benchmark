# gesummv: y = alpha * A * x + beta * B * x
# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y)
#
# Integer args: n=%rdi, A=%rsi, B=%rdx, tmp=%rcx, x=%r8, y=%r9
# FP args: alpha=%xmm0, beta=%xmm1

    .text
    .globl gesummv
    .type gesummv,@function
gesummv:
    pushq   %r15

    testq   %rdi, %rdi
    jle     .Lexit

    movq    %r8, %r15          # save base pointer to x

    movq    %rdi, %r11
    andq    $-4, %r11          # r11 = n rounded down to multiple of 4

    xorq    %rax, %rax         # i = 0

.Lrows:
    cmpq    %rdi, %rax
    jge     .Lexit

    vxorpd  %ymm2, %ymm2, %ymm2    # sumA vector accumulator
    vxorpd  %ymm3, %ymm3, %ymm3    # sumB vector accumulator

    movq    %r15, %r8          # reset x pointer to base
    xorq    %r10, %r10         # j = 0

.Linner_vec:
    cmpq    %r11, %r10
    jge     .Lreduce

    vmovupd (%rsi), %ymm4       # A[i][j..j+3]
    vmovupd (%rdx), %ymm5       # B[i][j..j+3]
    vmovupd (%r8), %ymm6        # x[j..j+3]

    vmulpd  %ymm6, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    vmulpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $32, %rsi
    addq    $32, %rdx
    addq    $32, %r8
    addq    $4, %r10
    jmp     .Linner_vec

.Lreduce:
    vextractf128 $1, %ymm2, %xmm4
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm4, %xmm2, %xmm2
    vaddpd  %xmm5, %xmm3, %xmm3
    vhaddpd %xmm2, %xmm2, %xmm2     # scalar sumA in low lane
    vhaddpd %xmm3, %xmm3, %xmm3     # scalar sumB in low lane

.Linner_scalar:
    cmpq    %rdi, %r10
    jge     .Lstore

    vmovsd  (%rsi), %xmm4
    vmovsd  (%rdx), %xmm5
    vmovsd  (%r8), %xmm6

    vmulsd  %xmm6, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    vmulsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    addq    $8, %rsi
    addq    $8, %rdx
    addq    $8, %r8
    incq    %r10
    jmp     .Linner_scalar

.Lstore:
    vmovsd  %xmm2, (%rcx)        # tmp[i] = sumA
    addq    $8, %rcx

    vmulsd  %xmm0, %xmm2, %xmm7  # alpha * sumA
    vmulsd  %xmm1, %xmm3, %xmm8  # beta * sumB
    vaddsd  %xmm8, %xmm7, %xmm7
    vmovsd  %xmm7, (%r9)         # y[i]
    addq    $8, %r9

    incq    %rax
    jmp     .Lrows

.Lexit:
    popq    %r15
    ret

    .size gesummv, .-gesummv
