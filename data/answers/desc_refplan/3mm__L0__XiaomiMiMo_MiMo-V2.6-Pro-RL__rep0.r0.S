/* void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D,
 *          double *G);
 *
 *   E (ni x nj) = A (ni x nk) * B (nk x nj)
 *   F (nj x nl) = C (nj x nm) * D (nm x nl)
 *   G (ni x nl) = E (ni x nj) * F (nj x nl)
 * All matrices are row major.  E and F are written (used as scratch after
 * they are consumed), G is the final output.
 *
 * System V ABI:  ni=nj..*(edi..r9), A/B/F/C/D/G on the stack.
 */

        .text
        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $128, %rsp              /* 48 (pushes) + 128 = 176 */

        /* copy every argument into a local frame so that the whole
           register file is free for the loops                        */
        movq    %rdi,   0(%rsp)         /* ni */
        movq    %rsi,   8(%rsp)         /* nj */
        movq    %rdx,  16(%rsp)         /* nk */
        movq    %rcx,  24(%rsp)         /* nl */
        movq    %r8,   32(%rsp)         /* nm */
        movq    %r9,   40(%rsp)         /* E  */
        movq    184(%rsp), %rax         /* A  (rsp0 + 8)  */
        movq    %rax,  48(%rsp)
        movq    192(%rsp), %rax         /* B  (rsp0 + 16) */
        movq    %rax,  56(%rsp)
        movq    200(%rsp), %rax         /* F  (rsp0 + 24) */
        movq    %rax,  64(%rsp)
        movq    208(%rsp), %rax         /* C  (rsp0 + 32) */
        movq    %rax,  72(%rsp)
        movq    216(%rsp), %rax         /* D  (rsp0 + 40) */
        movq    %rax,  80(%rsp)
        movq    224(%rsp), %rax         /* G  (rsp0 + 48) */
        movq    %rax,  88(%rsp)

        /* ==========================================================
           MATMUL Xoff, Yoff, Zoff, Poff, Roff, Qoff
             X (p x q) = Y (p x r) * Z (r x q)   (frame offsets)
           Register map:
             r12 = row of X            r13 = end of X rows
             r14 = row of Y            r15 = Z base
             rbp = 8*q (stride)        r10 = 8*(q & ~3) (vector bytes)
             r11 = r                   rbx = 8*r (Y row stride)
             r8  = Z row pointer (per k), r9 = k
             rdi / rsi / rax = cursors and loop bounds
           ========================================================== */
        .macro  MATMUL Xoff, Yoff, Zoff, Poff, Roff, Qoff

        movq    \Qoff(%rsp), %rax
        leaq    (,%rax,8), %rbp         /* rbp = 8*q            */
        andq    $-4, %rax               /* rax = q & ~3         */
        leaq    (,%rax,8), %r10         /* r10 = 8*(q & ~3)     */
        movq    \Poff(%rsp), %rax
        imulq   %rbp, %rax              /* rax = p*8*q          */
        movq    \Xoff(%rsp), %r12       /* r12 = X              */
        leaq    (%r12,%rax), %r13       /* r13 = X + p*8*q      */
        movq    \Yoff(%rsp), %r14       /* r14 = Y              */
        movq    \Zoff(%rsp), %r15       /* r15 = Z              */
        movq    \Roff(%rsp), %r11       /* r11 = r              */
        leaq    (,%r11,8), %rbx         /* rbx = 8*r            */
        vxorpd  %ymm3, %ymm3, %ymm3     /* zero, used to clear rows */

.Lrow\@:
        cmpq    %r13, %r12
        jae     .Ldone\@

        /* --- zero row i of X --------------------------------- */
        movq    %r12, %rdi
        leaq    (%r12,%r10), %rsi       /* end of vector part   */
.Lzvec\@:
        cmpq    %rsi, %rdi
        jae     .Lztail\@
        vmovupd %ymm3, (%rdi)
        addq    $32, %rdi
        jmp     .Lzvec\@
.Lztail\@:
        leaq    (%r12,%rbp), %rcx       /* end of row           */
.Lzscal\@:
        cmpq    %rcx, %rsi
        jae     .Lkinit\@
        vmovsd  %xmm3, (%rsi)
        addq    $8, %rsi
        jmp     .Lzscal\@

        /* --- accumulate over k -------------------------------- */
.Lkinit\@:
        xorq    %r9, %r9                /* k = 0                */
        movq    %r15, %r8               /* Z row pointer        */
.Lkloop\@:
        cmpq    %r11, %r9
        jae     .Lrowinc\@

        vbroadcastsd (%r14,%r9,8), %ymm0   /* ymm0 = Y[i][k]    */

        /* vector part: columns 0 .. (q & ~3)                   */
        leaq    (%r12,%r10), %rax       /* vector end           */
        movq    %r12, %rdi
        movq    %r8, %rsi
.Lvloop\@:
        cmpq    %rax, %rdi
        jae     .Lstail\@
        vmulpd  (%rsi), %ymm0, %ymm1    /* ymm1 = Y[i][k] * Z   */
        vaddpd  (%rdi), %ymm1, %ymm1    /* ymm1 += X            */
        vmovupd %ymm1, (%rdi)
        addq    $32, %rdi
        addq    $32, %rsi
        jmp     .Lvloop\@

        /* scalar tail: columns (q & ~3) .. q                   */
.Lstail\@:
        leaq    (%r12,%rbp), %rax       /* end of row           */
        leaq    (%r12,%r10), %rdi       /* first tail column    */
        leaq    (%r8,%r10), %rsi
.Lsloop\@:
        cmpq    %rax, %rdi
        jae     .Lkinc\@
        vmulsd  (%rsi), %xmm0, %xmm1
        vaddsd  (%rdi), %xmm1, %xmm1
        vmovsd  %xmm1, (%rdi)
        addq    $8, %rdi
        addq    $8, %rsi
        jmp     .Lsloop\@

.Lkinc\@:
        incq    %r9
        addq    %rbp, %r8               /* next row of Z        */
        jmp     .Lkloop\@

.Lrowinc\@:
        addq    %rbp, %r12              /* next row of X        */
        addq    %rbx, %r14              /* next row of Y        */
        jmp     .Lrow\@

.Ldone\@:
        .endm

        /* E (ni x nj) = A (ni x nk) * B (nk x nj) */
        MATMUL  40, 48, 56,  0, 16,  8

        /* F (nj x nl) = C (nj x nm) * D (nm x nl) */
        MATMUL  64, 72, 80,  8, 32, 24

        /* G (ni x nl) = E (ni x nj) * F (nj x nl) */
        MATMUL  88, 40, 64,  0,  8, 24

        vzeroupper
        addq    $128, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm3, .-mm3
