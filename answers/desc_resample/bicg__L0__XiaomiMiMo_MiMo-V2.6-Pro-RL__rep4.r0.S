/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r);
 *
 * System V AMD64:  rdi=m  rsi=n  rdx=A  rcx=s  r8=q  r9=p  r=16(%rbp)
 *
 * A is n x m, row major: A[i*m + j].  s,p have m doubles; q,r have n doubles.
 *
 * Every floating point operation is a plain IEEE multiply / add (no FMA) and
 * the accumulation order is exactly the one of the C reference (inner loop
 * over j increasing), therefore the produced doubles are bit identical to the
 * plain C implementation of the loops shown above.
 *
 * The inner loop processes 4 columns at a time: the s[] update is fully
 * vectorised (it is element independent), while the q[i] reduction is kept in
 * the original sequential order with scalar mul/add.
 */

    .text
    .p2align 4

    .globl  bicg
    .type   bicg, @function
bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r13          /* r13 = m                            */
    movq    %rcx, %r14          /* r14 = s (fixed base)               */
    movq    %r9,  %r15          /* r15 = p (fixed base)               */
    movq    %rdx, %r12          /* r12 = A (advanced by one row)      */
    movq    16(%rbp), %rbx      /* rbx = r (advanced one per row)     */
    movq    %rsi, %r10          /* r10 = rows left                     */

    /* ---------------- s[0 .. m-1] = 0.0 ---------------- */

    vxorpd  %ymm3, %ymm3, %ymm3
    movq    %r14, %rdi          /* walk over s                         */
    movq    %r13, %rax
    shrq    $2, %rax            /* m / 4                               */
    testq   %rax, %rax
    je      .Ls_tail
    .p2align 4
.Ls_vec:
    vmovupd %ymm3, (%rdi)       /* 4 doubles of +0.0                   */
    addq    $32, %rdi
    decq    %rax
    jne     .Ls_vec
.Ls_tail:
    movq    %r13, %rax
    andq    $3, %rax            /* m % 4                               */
    je      .Ls_done
.Ls_tail_loop:
    movq    $0, (%rdi)          /* 8 zero bytes == +0.0                */
    addq    $8, %rdi
    decq    %rax
    jne     .Ls_tail_loop
.Ls_done:

    /* ---------------- main loop over the rows ---------------- */

.Lrow_loop:
    vbroadcastsd (%rbx), %ymm3  /* r[i] in all 4 lanes                 */
    vmovsd  (%rbx), %xmm5       /* r[i] scalar (for the tail)          */
    vxorpd  %xmm0, %xmm0, %xmm0 /* q acc = 0.0                         */

    movq    %r12, %rdi          /* A[i*m]                              */
    movq    %r14, %rsi          /* s[0]                                */
    movq    %r15, %rdx          /* p[0]                                */

    movq    %r13, %rcx
    shrq    $2, %rcx            /* number of 4 wide chunks             */
    je      .Ltail

    .p2align 4
.Lchunk:
    /* --- vector part: s[j..j+3] += r[i] * A[i*m + j..j+3] --- */
    vmovupd (%rdi), %ymm1       /* a[0..3]                             */
    vmulpd  %ymm3, %ymm1, %ymm2 /* r[i] * a                            */
    vaddpd  (%rsi), %ymm2, %ymm2/* s + r[i]*a                          */
    vmovupd %ymm2, (%rsi)

    /* --- scalar part: q acc += A * p, in the original j order --- */
    vmovsd  (%rdi), %xmm4
    vmulsd  (%rdx), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    vmovsd  8(%rdi), %xmm4
    vmulsd  8(%rdx), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    vmovsd  16(%rdi), %xmm4
    vmulsd  16(%rdx), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    vmovsd  24(%rdi), %xmm4
    vmulsd  24(%rdx), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    addq    $32, %rdi
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jne     .Lchunk

    /* ---------------- tail: m % 4 columns ---------------- */
.Ltail:
    movq    %r13, %r11
    andq    $3, %r11
    je      .Lrow_done
.Ltail_loop:
    vmovsd  (%rdi), %xmm4           /* a = A[i*m + j]                  */
    vmulsd  %xmm5, %xmm4, %xmm2     /* r[i] * a                        */
    vaddsd  (%rsi), %xmm2, %xmm1    /* s[j] + r[i]*a                   */
    vmovsd  %xmm1, (%rsi)           /* s[j] = ...                      */
    vmulsd  (%rdx), %xmm4, %xmm4    /* a * p[j]                        */
    vaddsd  %xmm4, %xmm0, %xmm0     /* q acc += a*p[j]                 */
    addq    $8, %rdi
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r11
    jne     .Ltail_loop

.Lrow_done:
    vmovsd  %xmm0, (%r8)            /* q[i] = acc                      */

    addq    $8, %r8                 /* q++                             */
    addq    $8, %rbx                /* r++                             */
    leaq    (%r12,%r13,8), %r12     /* A += m elements                 */
    decq    %r10
    jne     .Lrow_loop

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
