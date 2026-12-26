    .text
    .globl gesummv
    .type gesummv, @function

// void gesummv(long n, double alpha, double beta,
//              const double *A, const double *B, double *tmp,
//              const double *x, double *y)
// rdi = n, xmm0 = alpha, xmm1 = beta,
// rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

gesummv:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13

    // broadcast alpha / beta
    vbroadcastsd %xmm0, %ymm14          // not strictly needed as ymm, but fine
    vmovapd  %xmm0, %xmm12              // alpha scalar
    vmovapd  %xmm1, %xmm13              // beta scalar

    movq    %rdi, %r10                  // n
    movq    %rdi, %r11
    shlq    $3, %r11                    // row stride in bytes = n*8

    movq    %rsi, %rbx                  // A row pointer
    movq    %rdx, %rbp                  // B row pointer
    xorq    %r12, %r12                  // i = 0

.Lrow_loop:
    // accumulators
    vxorpd  %ymm0, %ymm0, %ymm0         // A acc 0
    vxorpd  %ymm1, %ymm1, %ymm1         // A acc 1
    vxorpd  %ymm2, %ymm2, %ymm2         // B acc 0
    vxorpd  %ymm3, %ymm3, %ymm3         // B acc 1

    xorq    %rax, %rax                  // j = 0

    // ---- unrolled by 8 ----
    movq    %r10, %r13
    subq    $8, %r13                    // r13 = n - 8
    js      .Ltail4_pre

.Lloop8:
    vmovupd (%r8,%rax,8), %ymm4
    vmovupd 32(%r8,%rax,8), %ymm5

    vmovupd (%rbx,%rax,8), %ymm6
    vmovupd 32(%rbx,%rax,8), %ymm7
    vmovupd (%rbp,%rax,8), %ymm8
    vmovupd 32(%rbp,%rax,8), %ymm9

    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0
    vmulpd  %ymm5, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm1, %ymm1
    vmulpd  %ymm4, %ymm8, %ymm8
    vaddpd  %ymm8, %ymm2, %ymm2
    vmulpd  %ymm5, %ymm9, %ymm9
    vaddpd  %ymm9, %ymm3, %ymm3

    addq    $8, %rax
    cmpq    %r13, %rax
    jle     .Lloop8

.Ltail4_pre:
    // ---- remaining >= 4 ----
    movq    %r10, %r13
    subq    $4, %r13                    // n - 4
    cmpq    %r13, %rax
    jg      .Ltail1_pre

.Lloop4:
    vmovupd (%r8,%rax,8), %ymm4
    vmovupd (%rbx,%rax,8), %ymm6
    vmovupd (%rbp,%rax,8), %ymm8
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0
    vmulpd  %ymm4, %ymm8, %ymm8
    vaddpd  %ymm8, %ymm2, %ymm2
    addq    $4, %rax
    cmpq    %r13, %rax
    jle     .Lloop4

.Ltail1_pre:
    // horizontal reduce A: ymm0 + ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0         // xmm0 = sumA

    // horizontal reduce B: ymm2 + ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2         // xmm2 = sumB

    // ---- scalar tail ----
    cmpq    %r10, %rax
    jge     .Lrow_finish

.Lloop1:
    vmovsd  (%r8,%rax,8), %xmm4
    vmovsd  (%rbx,%rax,8), %xmm6
    vmovsd  (%rbp,%rax,8), %xmm8
    vmulsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm0, %xmm0
    vmulsd  %xmm4, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm2, %xmm2
    addq    $1, %rax
    cmpq    %r10, %rax
    jl      .Lloop1

.Lrow_finish:
    // tmp[i] = sumA
    vmovsd  %xmm0, (%rcx,%r12,8)
    // y[i] = alpha*sumA + beta*sumB
    vmulsd  %xmm12, %xmm0, %xmm0
    vmulsd  %xmm13, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%r12,8)

    addq    %r11, %rbx
    addq    %r11, %rbp
    addq    $1, %r12
    cmpq    %r10, %r12
    jl      .Lrow_loop

    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
.Ldone:
    ret

    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
