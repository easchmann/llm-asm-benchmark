    .text
    .globl atax
    .type atax, @function

/* void atax(long m, long n, const double *A, const double *x,
             double *y, double *tmp)
   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp          */

atax:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdi, %rdi
    jle     .Ldone
    testq   %rsi, %rsi
    jle     .Ldone

    movq    %rdi, %r10          /* m        */
    movq    %rsi, %r11          /* n        */
    /* %rdx = A, %rcx = x, %r8 = y, %r9 = tmp */

    movq    %r11, %r15
    shlq    $3, %r15            /* row stride in bytes = n*8 */

/* ---------------------------------------------------------------
   Phase 0: y[0..n-1] = 0
   --------------------------------------------------------------- */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
    movq    %r11, %rbx
    andq    $-4, %rbx           /* n rounded down to multiple of 4 */
.Lzero4:
    cmpq    %rbx, %rax
    jge     .Lzero1_pre
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lzero4
.Lzero1_pre:
.Lzero1:
    cmpq    %r11, %rax
    jge     .Lzero_done
    vmovsd  %xmm0, (%r8,%rax,8)
    incq    %rax
    jmp     .Lzero1
.Lzero_done:

/* ---------------------------------------------------------------
   Phase 1: tmp[i] = sum_j A[i*n+j] * x[j]
   --------------------------------------------------------------- */
    xorq    %r12, %r12          /* i = 0 */
    movq    %rdx, %r13          /* row pointer = A */

.Lrow1_loop:
    cmpq    %r10, %r12
    jge     .Lphase2

    vxorpd  %ymm1, %ymm1, %ymm1     /* acc0 */
    vxorpd  %ymm2, %ymm2, %ymm2     /* acc1 */
    xorq    %rax, %rax              /* j = 0 */

    movq    %r11, %rbx
    andq    $-8, %rbx
    testq   %rbx, %rbx
    jz      .Lp1_tail4_pre

.Lp1_8:
    vmovupd (%r13,%rax,8), %ymm3
    vmovupd 32(%r13,%rax,8), %ymm4
    vmovupd (%rcx,%rax,8), %ymm5
    vmovupd 32(%rcx,%rax,8), %ymm6
    vmulpd  %ymm5, %ymm3, %ymm3
    vmulpd  %ymm6, %ymm4, %ymm4
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm2, %ymm2
    addq    $8, %rax
    cmpq    %rbx, %rax
    jl      .Lp1_8

.Lp1_tail4_pre:
    vaddpd  %ymm2, %ymm1, %ymm1
    movq    %r11, %rbx
    andq    $-4, %rbx
.Lp1_4:
    cmpq    %rbx, %rax
    jge     .Lp1_1_pre
    vmovupd (%r13,%rax,8), %ymm3
    vmovupd (%rcx,%rax,8), %ymm5
    vmulpd  %ymm5, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $4, %rax
    jmp     .Lp1_4

.Lp1_1_pre:
    /* horizontal sum of ymm1 into xmm0 */
    vextractf128 $1, %ymm1, %xmm7
    vaddpd  %xmm7, %xmm1, %xmm7
    vunpckhpd %xmm7, %xmm7, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm0

.Lp1_1:
    cmpq    %r11, %rax
    jge     .Lp1_store
    vmovsd  (%r13,%rax,8), %xmm3
    vmulsd  (%rcx,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    incq    %rax
    jmp     .Lp1_1

.Lp1_store:
    vmovsd  %xmm0, (%r9,%r12,8)
    addq    %r15, %r13
    incq    %r12
    jmp     .Lrow1_loop

/* ---------------------------------------------------------------
   Phase 2: y += tmp[i] * A[i,:]
   --------------------------------------------------------------- */
.Lphase2:
    xorq    %r12, %r12
    movq    %rdx, %r13

.Lrow2_loop:
    cmpq    %r10, %r12
    jge     .Ldone

    vbroadcastsd (%r9,%r12,8), %ymm0    /* t = tmp[i] */
    xorq    %rax, %rax

    movq    %r11, %rbx
    andq    $-8, %rbx
    testq   %rbx, %rbx
    jz      .Lp2_4_pre

.Lp2_8:
    vmovupd (%r13,%rax,8), %ymm1
    vmovupd 32(%r13,%rax,8), %ymm2
    vmovupd (%r8,%rax,8), %ymm3
    vmovupd 32(%r8,%rax,8), %ymm4
    vmulpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm4, %ymm4
    vmovupd %ymm3, (%r8,%rax,8)
    vmovupd %ymm4, 32(%r8,%rax,8)
    addq    $8, %rax
    cmpq    %rbx, %rax
    jl      .Lp2_8

.Lp2_4_pre:
    movq    %r11, %rbx
    andq    $-4, %rbx
.Lp2_4:
    cmpq    %rbx, %rax
    jge     .Lp2_1
    vmovupd (%r13,%rax,8), %ymm1
    vmovupd (%r8,%rax,8), %ymm3
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lp2_4

.Lp2_1:
    cmpq    %r11, %rax
    jge     .Lp2_next
    vmovsd  (%r13,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r8,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rax,8)
    incq    %rax
    jmp     .Lp2_1

.Lp2_next:
    addq    %r15, %r13
    incq    %r12
    jmp     .Lrow2_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
