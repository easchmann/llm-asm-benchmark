    .text
    .globl  mm2
    .type   mm2, @function

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /*
     * Arguments:
     *   r12 = ni, r13 = nj, r14 = nk, r15 = nl
     *   rbx = tmp, r9 = current A row, r10 = B
     *   ymm14 = alpha broadcast, ymm15 = beta broadcast
     */
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15
    movq    %r8, %rbx
    movq    16(%rbp), %r10

    vbroadcastsd %xmm0, %ymm14
    vbroadcastsd %xmm1, %ymm15

    /* First stage: tmp = A * B.  Alpha is applied in the second stage. */
    movq    %r13, %r8
    shlq    $3, %r8                 /* B and tmp row stride in bytes */
    movq    %rbx, %rsi              /* current tmp row */
    movq    %r12, %r11
    testq   %r11, %r11
    jz      .Lsecond_setup

.Lfirst_row:
    xorl    %edi, %edi              /* column index j */

.Lfirst_vec16_test:
    movq    %r13, %rax
    subq    %rdi, %rax
    cmpq    $16, %rax
    jl      .Lfirst_vec4_test

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    movq    %r9, %rax               /* A[i][k] */
    leaq    (%r10,%rdi,8), %rcx      /* B[k][j] */
    movq    %r14, %rdx

.Lfirst_k16:
    vbroadcastsd (%rax), %ymm4

    vmovupd 0(%rcx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0

    vmovupd 32(%rcx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1

    vmovupd 64(%rcx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    vmovupd 96(%rcx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $8, %rax
    addq    %r8, %rcx
    decq    %rdx
    jnz     .Lfirst_k16

    vmovupd %ymm0, 0(%rsi,%rdi,8)
    vmovupd %ymm1, 32(%rsi,%rdi,8)
    vmovupd %ymm2, 64(%rsi,%rdi,8)
    vmovupd %ymm3, 96(%rsi,%rdi,8)

    addq    $16, %rdi
    jmp     .Lfirst_vec16_test

.Lfirst_vec4_test:
    movq    %r13, %rax
    subq    %rdi, %rax
    cmpq    $4, %rax
    jl      .Lfirst_scalar_test

    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r9, %rax
    leaq    (%r10,%rdi,8), %rcx
    movq    %r14, %rdx

.Lfirst_k4:
    vbroadcastsd (%rax), %ymm4
    vmovupd (%rcx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0

    addq    $8, %rax
    addq    %r8, %rcx
    decq    %rdx
    jnz     .Lfirst_k4

    vmovupd %ymm0, (%rsi,%rdi,8)
    addq    $4, %rdi
    jmp     .Lfirst_vec4_test

.Lfirst_scalar_test:
    cmpq    %r13, %rdi
    jge     .Lfirst_row_done

.Lfirst_scalar:
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %r9, %rax
    leaq    (%r10,%rdi,8), %rcx
    movq    %r14, %rdx

.Lfirst_k1:
    vmovsd  (%rax), %xmm1
    vmulsd  (%rcx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %rax
    addq    %r8, %rcx
    decq    %rdx
    jnz     .Lfirst_k1

    vmovsd  %xmm0, (%rsi,%rdi,8)
    incq    %rdi
    jmp     .Lfirst_scalar_test

.Lfirst_row_done:
    leaq    (%r9,%r14,8), %r9       /* next A row */
    addq    %r8, %rsi               /* next tmp row */
    decq    %r11
    jnz     .Lfirst_row

.Lsecond_setup:
    /*
     * Second stage:
     *   D = alpha * (tmp * C) + beta * D
     *
     * r10 = C, r9 = current D row, rsi = current tmp row
     * r8 = C and D row stride in bytes.
     */
    movq    24(%rbp), %r10
    movq    32(%rbp), %r9
    movq    %r15, %r8
    shlq    $3, %r8
    movq    %rbx, %rsi
    movq    %r12, %r11
    testq   %r11, %r11
    jz      .Ldone

.Lsecond_row:
    xorl    %edi, %edi

.Lsecond_vec16_test:
    movq    %r15, %rax
    subq    %rdi, %rax
    cmpq    $16, %rax
    jl      .Lsecond_vec4_test

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    movq    %rsi, %rax              /* tmp[i][k] */
    leaq    (%r10,%rdi,8), %rcx      /* C[k][j] */
    movq    %r13, %rdx              /* k = 0 .. nj-1 */

.Lsecond_k16:
    vbroadcastsd (%rax), %ymm4

    vmovupd 0(%rcx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0

    vmovupd 32(%rcx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1

    vmovupd 64(%rcx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    vmovupd 96(%rcx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $8, %rax
    addq    %r8, %rcx
    decq    %rdx
    jnz     .Lsecond_k16

    vmulpd  %ymm14, %ymm0, %ymm0
    vmovupd 0(%r9,%rdi,8), %ymm5
    vmulpd  %ymm15, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, 0(%r9,%rdi,8)

    vmulpd  %ymm14, %ymm1, %ymm1
    vmovupd 32(%r9,%rdi,8), %ymm5
    vmulpd  %ymm15, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vmovupd %ymm1, 32(%r9,%rdi,8)

    vmulpd  %ymm14, %ymm2, %ymm2
    vmovupd 64(%r9,%rdi,8), %ymm5
    vmulpd  %ymm15, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmovupd %ymm2, 64(%r9,%rdi,8)

    vmulpd  %ymm14, %ymm3, %ymm3
    vmovupd 96(%r9,%rdi,8), %ymm5
    vmulpd  %ymm15, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, 96(%r9,%rdi,8)

    addq    $16, %rdi
    jmp     .Lsecond_vec16_test

.Lsecond_vec4_test:
    movq    %r15, %rax
    subq    %rdi, %rax
    cmpq    $4, %rax
    jl      .Lsecond_scalar_test

    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rsi, %rax
    leaq    (%r10,%rdi,8), %rcx
    movq    %r13, %rdx

.Lsecond_k4:
    vbroadcastsd (%rax), %ymm4
    vmovupd (%rcx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0

    addq    $8, %rax
    addq    %r8, %rcx
    decq    %rdx
    jnz     .Lsecond_k4

    vmulpd  %ymm14, %ymm0, %ymm0
    vmovupd (%r9,%rdi,8), %ymm5
    vmulpd  %ymm15, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rdi,8)

    addq    $4, %rdi
    jmp     .Lsecond_vec4_test

.Lsecond_scalar_test:
    cmpq    %r15, %rdi
    jge     .Lsecond_row_done

.Lsecond_scalar:
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %rsi, %rax
    leaq    (%r10,%rdi,8), %rcx
    movq    %r13, %rdx

.Lsecond_k1:
    vmovsd  (%rax), %xmm1
    vmulsd  (%rcx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %rax
    addq    %r8, %rcx
    decq    %rdx
    jnz     .Lsecond_k1

    vmulsd  %xmm14, %xmm0, %xmm0
    vmovsd  (%r9,%rdi,8), %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rdi,8)

    incq    %rdi
    jmp     .Lsecond_scalar_test

.Lsecond_row_done:
    leaq    (%rsi,%r13,8), %rsi     /* next tmp row */
    addq    %r8, %r9                /* next D row */
    decq    %r11
    jnz     .Lsecond_row

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
