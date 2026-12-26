    .text
    .globl  syrk
    .type   syrk, @function

/* horizontal sum of ymm \y (whose low half is \x) into scalar \x */
    .macro HSUM4 y, x
    vextractf128 $1, \y, %xmm13
    vaddpd  %xmm13, \x, \x
    vhaddpd \x, \x, \x
    .endm

/*
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A)
 *   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 *
 * stack frame:  0(%rsp) = m*8        (row stride of A, bytes)
 *               8(%rsp) = (m&~3)*8   (vector part limit of k)
 *              16(%rsp) = n*8        (row stride of C, bytes)
 */
syrk:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp

    vmovapd %xmm0, %xmm15           /* alpha */
    vmovapd %xmm1, %xmm14           /* beta  */

    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rsi, %rax
    shlq    $3, %rax
    movq    %rax, 0(%rsp)           /* m8 */
    movq    %rsi, %rax
    andq    $-4, %rax
    shlq    $3, %rax
    movq    %rax, 8(%rsp)           /* klimit */
    movq    %rdi, %rax
    shlq    $3, %rax
    movq    %rax, 16(%rsp)          /* n8 */

    xorq    %r8, %r8                /* i = 0           */
    movq    %rcx, %r9               /* Ai = A + i*m    */
    movq    %rdx, %r10              /* Ci = C + i*n    */

/* ---------------------------------------------------------- i loop */
.Li_loop:
    xorq    %r11, %r11              /* j = 0           */
    movq    %rcx, %r12              /* Aj0 = A + j*m   */

/* ------------------------------------------- four j rows at a time */
.Lj4_check:
    leaq    3(%r11), %rax
    cmpq    %r8, %rax
    jg      .Lj1_check              /* j+3 > i ?  -> scalar j path */

    movq    0(%rsp), %rbp           /* m8 */
    leaq    (%r12,%rbp), %r13
    leaq    (%r13,%rbp), %r14
    leaq    (%r14,%rbp), %r15

    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3

    xorq    %rbx, %rbx              /* k offset in bytes */
    movq    8(%rsp), %rax           /* klimit            */
    cmpq    %rax, %rbx
    jae     .Lk4_done
.Lk4_loop:
    vmovupd (%r9,%rbx), %ymm4
    vmulpd  (%r12,%rbx), %ymm4, %ymm5
    vmulpd  (%r13,%rbx), %ymm4, %ymm6
    vmulpd  (%r14,%rbx), %ymm4, %ymm7
    vmulpd  (%r15,%rbx), %ymm4, %ymm8
    vaddpd  %ymm5, %ymm0, %ymm0
    vaddpd  %ymm6, %ymm1, %ymm1
    vaddpd  %ymm7, %ymm2, %ymm2
    vaddpd  %ymm8, %ymm3, %ymm3
    addq    $32, %rbx
    cmpq    %rax, %rbx
    jb      .Lk4_loop
.Lk4_done:
    HSUM4   %ymm0, %xmm0
    HSUM4   %ymm1, %xmm1
    HSUM4   %ymm2, %xmm2
    HSUM4   %ymm3, %xmm3

    /* scalar tail over k (m mod 4) */
    movq    0(%rsp), %rax           /* m8 */
    cmpq    %rax, %rbx
    jae     .Lt4_done
.Lt4_loop:
    vmovsd  (%r9,%rbx), %xmm4
    vmulsd  (%r12,%rbx), %xmm4, %xmm5
    vmulsd  (%r13,%rbx), %xmm4, %xmm6
    vmulsd  (%r14,%rbx), %xmm4, %xmm7
    vmulsd  (%r15,%rbx), %xmm4, %xmm8
    vaddsd  %xmm5, %xmm0, %xmm0
    vaddsd  %xmm6, %xmm1, %xmm1
    vaddsd  %xmm7, %xmm2, %xmm2
    vaddsd  %xmm8, %xmm3, %xmm3
    addq    $8, %rbx
    cmpq    %rax, %rbx
    jb      .Lt4_loop
.Lt4_done:

    leaq    (%r10,%r11,8), %rax     /* &C[i*n + j] */

    vmulsd  %xmm15, %xmm0, %xmm0
    vmulsd  0(%rax), %xmm14, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, 0(%rax)

    vmulsd  %xmm15, %xmm1, %xmm1
    vmulsd  8(%rax), %xmm14, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1
    vmovsd  %xmm1, 8(%rax)

    vmulsd  %xmm15, %xmm2, %xmm2
    vmulsd  16(%rax), %xmm14, %xmm6
    vaddsd  %xmm6, %xmm2, %xmm2
    vmovsd  %xmm2, 16(%rax)

    vmulsd  %xmm15, %xmm3, %xmm3
    vmulsd  24(%rax), %xmm14, %xmm7
    vaddsd  %xmm7, %xmm3, %xmm3
    vmovsd  %xmm3, 24(%rax)

    addq    $4, %r11
    movq    0(%rsp), %rbp
    leaq    (%r15,%rbp), %r12       /* Aj0 += 4*m8 */
    jmp     .Lj4_check

/* ------------------------------------------------ single j (j <= i) */
.Lj1_check:
    cmpq    %r8, %r11
    jg      .Lj_done

    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    xorq    %rbx, %rbx
    movq    8(%rsp), %rax           /* klimit */
    cmpq    %rax, %rbx
    jae     .Lk1_done
.Lk1_loop:
    vmovupd (%r9,%rbx), %ymm4
    vmulpd  (%r12,%rbx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $32, %rbx
    cmpq    %rax, %rbx
    jb      .Lk1_loop
.Lk1_done:
    HSUM4   %ymm0, %xmm0

    movq    0(%rsp), %rax           /* m8 */
    cmpq    %rax, %rbx
    jae     .Lt1_done
.Lt1_loop:
    vmovsd  (%r9,%rbx), %xmm4
    vmulsd  (%r12,%rbx), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    addq    $8, %rbx
    cmpq    %rax, %rbx
    jb      .Lt1_loop
.Lt1_done:

    leaq    (%r10,%r11,8), %rax     /* &C[i*n + j] */
    vmulsd  %xmm15, %xmm0, %xmm0
    vmulsd  (%rax), %xmm14, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)

    incq    %r11
    movq    0(%rsp), %rbp
    addq    %rbp, %r12
    jmp     .Lj1_check

/* ------------------------------------------------------ next i row */
.Lj_done:
    movq    0(%rsp), %rbp
    addq    %rbp, %r9               /* Ai += m8 */
    movq    16(%rsp), %rbp
    addq    %rbp, %r10              /* Ci += n8 */
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Li_loop

.Ldone:
    vzeroupper
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
