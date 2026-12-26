    .text
    .globl gesummv
    .type gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B, double *tmp,
#              const double *x, double *y)
#
# rdi = n, xmm0 = alpha, xmm1 = beta,
# rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
#
# y[i] = alpha * sum_j A[i][j]*x[j] + beta * sum_j B[i][j]*x[j]

gesummv:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    testq   %rdi, %rdi
    jle     .Ldone

    vmovapd %xmm0, %xmm12               # alpha
    vmovapd %xmm1, %xmm13               # beta

    movq    %rdi, %r10                  # n
    movq    %rsi, %r11                  # A row pointer
    movq    %rdx, %rbx                  # B row pointer
    movq    %r10, %r15
    shlq    $3, %r15                    # row stride in bytes = n*8

    xorq    %r12, %r12                  # i = 0

.Lrow_loop:
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3

    xorq    %r13, %r13                  # j = 0

    movq    %r10, %r14
    subq    $8, %r14                    # n - 8 (unsigned compare guard below)
    jb      .Lreduce_pairs

.Lloop8:
    vmovupd (%r8,%r13,8), %ymm4
    vmovupd 32(%r8,%r13,8), %ymm5

    vmovupd (%r11,%r13,8), %ymm6
    vmovupd 32(%r11,%r13,8), %ymm7
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0
    vmulpd  %ymm5, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2

    vmovupd (%rbx,%r13,8), %ymm8
    vmovupd 32(%rbx,%r13,8), %ymm9
    vmulpd  %ymm4, %ymm8, %ymm8
    vaddpd  %ymm8, %ymm1, %ymm1
    vmulpd  %ymm5, %ymm9, %ymm9
    vaddpd  %ymm9, %ymm3, %ymm3

    addq    $8, %r13
    cmpq    %r14, %r13
    jbe     .Lloop8

.Lreduce_pairs:
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1

    # ---- optional single 4-element step ----
    movq    %r10, %r14
    subq    $4, %r14
    jb      .Lhreduce
    cmpq    %r14, %r13
    ja      .Lhreduce

    vmovupd (%r8,%r13,8), %ymm4
    vmovupd (%r11,%r13,8), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0
    vmovupd (%rbx,%r13,8), %ymm8
    vmulpd  %ymm4, %ymm8, %ymm8
    vaddpd  %ymm8, %ymm1, %ymm1
    addq    $4, %r13

.Lhreduce:
    vextractf128 $1, %ymm0, %xmm5
    vaddpd  %xmm5, %xmm0, %xmm10
    vunpckhpd %xmm10, %xmm10, %xmm5
    vaddsd  %xmm5, %xmm10, %xmm10

    vextractf128 $1, %ymm1, %xmm5
    vaddpd  %xmm5, %xmm1, %xmm11
    vunpckhpd %xmm11, %xmm11, %xmm5
    vaddsd  %xmm5, %xmm11, %xmm11

.Lscalar_loop:
    cmpq    %r10, %r13
    jge     .Lrow_finish
    vmovsd  (%r8,%r13,8), %xmm4
    vmovsd  (%r11,%r13,8), %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm10, %xmm10
    vmovsd  (%rbx,%r13,8), %xmm8
    vmulsd  %xmm4, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm11, %xmm11
    incq    %r13
    jmp     .Lscalar_loop

.Lrow_finish:
    vmulsd  %xmm12, %xmm10, %xmm10
    vmulsd  %xmm13, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vmovsd  %xmm10, (%r9,%r12,8)

    addq    %r15, %r11
    addq    %r15, %rbx
    incq    %r12
    cmpq    %r10, %r12
    jl      .Lrow_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
