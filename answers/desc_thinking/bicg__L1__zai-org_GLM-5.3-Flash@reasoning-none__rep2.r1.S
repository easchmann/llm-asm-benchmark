/* call-id: 209596 */
/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 * A: n x m row-major (A[i][j] = A[i*m + j]);  s, p: m doubles;  q, r: n doubles.
 *
 * Computes:
 *     s[j] = 0.0                                for j = 0 .. m-1
 *     for i = 0 .. n-1:
 *         q[i] = sum_j A[i][j] * p[j]
 *         s[j] = s[j] + r[i] * A[i][j]          for j = 0 .. m-1
 *
 * GNU assembler (AT&T syntax), x86-64 Linux, System V ABI.
 * Uses AVX (256-bit) only -- no AVX-512, no FMA, no function calls.
 *
 * Bug fix vs. previous version: the scalar-tail loop accumulated into
 * %ymm1 with VEX.128 vaddsd.  Every VEX.128 instruction zeroes bits
 * 255:128 of its destination, so each tail iteration destroyed the
 * lane2/lane3 partial sums (S2,S3) that the 4-wide vector loop had
 * already accumulated.  That corrupted q[i] whenever m%4 != 0 AND
 * m/4 > 0 (m=7,13 failed; m=1 with 0 blocks and m=300 with 0 tail
 * were accidentally fine).  The tail partial sum now lives in its own
 * register %xmm6 and is folded in during the horizontal reduction,
 * after the high lanes have been extracted.
 */

    .text
    .p2align 4, 0x90

    .globl  bicg
    .type   bicg, @function

bicg:
    /* Save callee-saved registers. */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Args: %rdi=m  %rsi=n  %rdx=A  %rcx=s  %r8=q  %r9=p  56(%rsp)=r */
    movq    %rsi, %rbx              /* %rbx = n */
    movq    %r8,  %r13              /* %r13 = q (bumped by 8 bytes per row) */
    movq    %r9,  %r14              /* %r14 = p */
    movq    %rdi, %r10              /* %r10 = m */
    movq    %rcx, %r12              /* %r12 = s */
    movq    56(%rsp), %r15          /* %r15 = r (7th argument, on the stack) */

    movq    %r10, %rbp
    shrq    $2, %rbp                /* %rbp = m/4 : full 4-double blocks per row */
    movq    %r10, %r9
    andq    $3, %r9                 /* %r9  = m%4 : scalar tail length per row */

    movq    %rdx, %rdi              /* %rdi = base of the current row of A */

    /* ---------------- s[0 .. m-1] = 0.0 ---------------- */
    vpxor   %xmm0, %xmm0, %xmm0     /* %ymm0 = broadcast zero */
    movq    %r12, %rax
    movq    %rbp, %rcx
    testq   %rcx, %rcx
    jz      .Lzero_tail
.Lzero_vec:
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    decq    %rcx
    jnz     .Lzero_vec
.Lzero_tail:
    movq    %r9, %rcx
    testq   %rcx, %rcx
    jz      .Lzero_done
.Lzero_scl:
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax
    decq    %rcx
    jnz     .Lzero_scl
.Lzero_done:

    /* ---------------- main loop over rows i = 0 .. n-1 ---------------- */
    xorl    %r11d, %r11d            /* i = 0 */
    .p2align 4, 0x90
.Lrow:
    vbroadcastsd (%r15,%r11,8), %ymm2
                                    /* %ymm2 = r[i] in every lane */
    vpxor   %xmm1, %xmm1, %xmm1     /* %ymm1 = 4-lane q accumulator (blocks) */
    vpxor   %xmm6, %xmm6, %xmm6     /* %xmm6 = separate scalar-tail q accumulator */
    movq    %rdi, %rax              /* %rax = &A[i][0] */
    movq    %r14, %rsi              /* %rsi = &p[0]    */
    movq    %r12, %rdx              /* %rdx = &s[0]    */
    movq    %r9,  %r8               /* tail length     */
    movq    %rbp, %rcx              /* block count     */
    testq   %rcx, %rcx
    jz      .Ltail

    .p2align 4, 0x90
.Lvec:
    vmovupd (%rax), %ymm3          /* A[i][j .. j+3]     */
    vmovupd (%rsi), %ymm4          /* p[j .. j+3]        */
    vmulpd  %ymm3, %ymm4, %ymm4    /* A * p              */
    vaddpd  %ymm4, %ymm1, %ymm1    /* qacc += A*p        */
    vmovupd (%rdx), %ymm4          /* s[j .. j+3]        */
    vmulpd  %ymm2, %ymm3, %ymm5    /* r[i] * A           */
    vaddpd  %ymm5, %ymm4, %ymm4    /* s + r[i]*A         */
    vmovupd %ymm4, (%rdx)          /* store s[j .. j+3]  */
    addq    $32, %rax
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lvec

    testq   %r8, %r8
    jz      .Lqstore
.Ltail:
    vmovsd  (%rax), %xmm3          /* A[i][j]            */
    vmulsd  (%rsi), %xmm3, %xmm4   /* A * p              */
    vaddsd  %xmm4, %xmm6, %xmm6    /* tail partial += A*p (no touch on %ymm1) */
    vmulsd  %xmm2, %xmm3, %xmm4    /* r[i] * A           */
    vaddsd  (%rdx), %xmm4, %xmm4   /* s + r[i]*A         */
    vmovsd  %xmm4, (%rdx)
    addq    $8, %rax
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r8
    jnz     .Ltail

.Lqstore:
    /* Horizontal sum of 4 lanes {S0,S1,S2,S3} in %ymm1 plus tail partial in %xmm6 */
    vextractf128 $1, %ymm1, %xmm3  /* %xmm3 = {S2, S3}                    */
    vaddpd  %xmm3, %xmm1, %xmm1    /* lane0 = S0+S2, lane1 = S1+S3        */
    vaddsd  %xmm6, %xmm1, %xmm1    /* lane0 = S0+S2+tail (upper bits now
                                      irrelevant, already extracted)      */
    vunpckhpd %xmm1, %xmm1, %xmm3  /* %xmm3 = {S1+S3, S1+S3}              */
    vaddsd  %xmm3, %xmm1, %xmm1    /* q[i] = (S0+S2+tail) + (S1+S3)       */
    vmovsd  %xmm1, (%r13)
    addq    $8, %r13

    /* Advance row base pointer and row index. */
    leaq    (%rdi,%r10,8), %rdi
    incq    %r11
    cmpq    %rbx, %r11
    jb      .Lrow

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   bicg, .-bicg
