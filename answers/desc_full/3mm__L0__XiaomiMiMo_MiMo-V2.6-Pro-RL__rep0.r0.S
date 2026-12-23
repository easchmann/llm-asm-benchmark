/* ------------------------------------------------------------------
 * mm3 - chained matrix multiplications
 *
 *   E (ni x nj) = A (ni x nk) * B (nk x nj)
 *   F (nj x nl) = C (nj x nm) * D (nm x nl)
 *   G (ni x nl) = E (ni x nj) * F (nj x nl)
 *
 * All matrices are row-major.  Accumulation for each output element is
 * performed in exactly the same order as the reference loops
 * (k = 0 .. q-1, one double multiply and one double add per step), so
 * the results are bit-identical to the scalar reference.
 *
 * Uses AVX / AVX2 only (no FMA, no AVX-512), performs no function calls.
 * ------------------------------------------------------------------ */

        .text
        .avx2

/* ------------------------------------------------------------------
 * MATMUL P, Q, R, XB, YB, ZB
 *
 *   X(p x r) = Y(p x q) * Z(q x r)     (row-major)
 *
 * P, Q, R, XB, YB, ZB are the stack frame offsets (see mm3 below) that
 * hold the outer dimension p, the inner dimension q, the number of
 * columns r, and the base pointers of X, Y and Z.
 *
 * Register usage:
 *   r12 = p        r13 = q        r14 = r        r15 = r*8 (X/Z row step)
 *   rbx = q*8 (Y row step)        rbp = Z base
 *   rdi = &X[i][0]  rsi = &Y[i][0]  rax = i
 *   r11 = r & ~3 (number of columns handled in 16-element blocks)
 *   r10, r9, rdx, rcx, xmm/ymm0..5 are scratch
 * ------------------------------------------------------------------ */
        .macro  MATMUL P, Q, R, XB, YB, ZB

        movq    \P(%rsp), %r12          /* p  */
        movq    \Q(%rsp), %r13          /* q  */
        movq    \R(%rsp), %r14          /* r  */
        movq    \XB(%rsp), %rdi         /* X row pointer        */
        movq    \YB(%rsp), %rsi         /* Y row pointer        */
        movq    \ZB(%rsp), %rbp         /* Z base pointer       */
        movq    %r14, %r15
        shlq    $3, %r15                /* r*8 : X and Z row step */
        movq    %r13, %rbx
        shlq    $3, %rbx                /* q*8 : Y row step     */
        movq    %r14, %r11
        andq    $-4, %r11               /* columns in 4-wide blocks */
        xorl    %eax, %eax              /* i = 0 */

/* ---- row loop -------------------------------------------------- */
.Lr\@:
        xorl    %r10d, %r10d            /* column block index jb = 0 */

/* ---- 16-column (4 x ymm) blocks -------------------------------- */
.Lb\@:
        cmpq    %r11, %r10
        jae     .Lt\@                   /* remainder columns?   */

        leaq    (%rbp,%r10,8), %r9      /* &Z[0][jb]            */
        vxorpd  %ymm0, %ymm0, %ymm0     /* 4 accumulators       */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        xorl    %ecx, %ecx              /* k = 0                */
        movq    %rsi, %rdx              /* walk along Y[i][k]   */

.Lk4\@:
        cmpq    %r13, %rcx
        jae     .Ld4\@
        vbroadcastsd (%rdx), %ymm4      /* a = Y[i][k]          */
        addq    $8, %rdx

        vmovupd (%r9), %ymm5            /* 16 values of Z[k][jb..] */
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0

        vmovupd 32(%r9), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1

        vmovupd 64(%r9), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2

        vmovupd 96(%r9), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3

        addq    %r15, %r9               /* next row of Z        */
        incq    %rcx
        jmp     .Lk4\@

.Ld4\@:
        vmovupd %ymm0, (%rdi,%r10,8)
        vmovupd %ymm1, 32(%rdi,%r10,8)
        vmovupd %ymm2, 64(%rdi,%r10,8)
        vmovupd %ymm3, 96(%rdi,%r10,8)
        addq    $4, %r10
        jmp     .Lb\@

/* ---- remainder: 2 columns ------------------------------------- */
.Lt\@:
        movq    %r14, %rdx
        subq    %r10, %rdx              /* remaining columns    */
        cmpq    $2, %rdx
        jb      .Lt1\@

        leaq    (%rbp,%r10,8), %r9      /* &Z[0][jb]            */
        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        xorl    %ecx, %ecx              /* k = 0                */
        movq    %rsi, %rdx

.Lk2\@:
        cmpq    %r13, %rcx
        jae     .Ld2\@
        vbroadcastsd (%rdx), %xmm4      /* a = Y[i][k]          */
        addq    $8, %rdx

        vmovupd (%r9), %xmm5
        vmulpd  %xmm4, %xmm5, %xmm5
        vaddpd  %xmm5, %xmm0, %xmm0

        vmovupd 16(%r9), %xmm5
        vmulpd  %xmm4, %xmm5, %xmm5
        vaddpd  %xmm5, %xmm1, %xmm1

        addq    %r15, %r9
        incq    %rcx
        jmp     .Lk2\@

.Ld2\@:
        vmovupd %xmm0, (%rdi,%r10,8)
        vmovupd %xmm1, 16(%rdi,%r10,8)
        addq    $2, %r10

/* ---- remainder: last single column ---------------------------- */
.Lt1\@:
        cmpq    %r14, %r10
        jae     .Ln\@

        leaq    (%rbp,%r10,8), %r9      /* &Z[0][jb]            */
        vxorpd  %xmm0, %xmm0, %xmm0     /* acc = 0.0            */
        xorl    %ecx, %ecx              /* k = 0                */
        movq    %rsi, %rdx

.Lk1\@:
        cmpq    %r13, %rcx
        jae     .Ld1\@
        vmovsd  (%rdx), %xmm4
        addq    $8, %rdx
        vmovsd  (%r9), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm0, %xmm0
        addq    %r15, %r9
        incq    %rcx
        jmp     .Lk1\@

.Ld1\@:
        vmovsd  %xmm0, (%rdi,%r10,8)

/* ---- next row of X and Y -------------------------------------- */
.Ln\@:
        addq    %r15, %rdi              /* next row of X        */
        addq    %rbx, %rsi              /* next row of Y        */
        incq    %rax
        cmpq    %r12, %rax
        jb      .Lr\@

        .endm

/* ==================================================================
 * mm3
 * ================================================================== */
        .p2align 4
        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        subq    $0x88, %rsp             /* keeps stack 16-byte aligned */

        /* arguments passed in registers */
        movq    %rdi, 0x00(%rsp)        /* ni */
        movq    %rsi, 0x08(%rsp)        /* nj */
        movq    %rdx, 0x10(%rsp)        /* nk */
        movq    %rcx, 0x18(%rsp)        /* nl */
        movq    %r8,  0x20(%rsp)        /* nm */
        movq    %r9,  0x48(%rsp)        /* E  */

        /* arguments passed on the stack (0xB8 + 8/16/...) */
        movq    0xC0(%rsp), %rax        /* A */
        movq    %rax, 0x28(%rsp)
        movq    0xC8(%rsp), %rax        /* B */
        movq    %rax, 0x30(%rsp)
        movq    0xD0(%rsp), %rax        /* F */
        movq    %rax, 0x50(%rsp)
        movq    0xD8(%rsp), %rax        /* C */
        movq    %rax, 0x38(%rsp)
        movq    0xE0(%rsp), %rax        /* D */
        movq    %rax, 0x40(%rsp)
        movq    0xE8(%rsp), %rax        /* G */
        movq    %rax, 0x58(%rsp)

        /* E (ni x nj) = A (ni x nk) * B (nk x nj) */
        MATMUL  0x00, 0x10, 0x08, 0x48, 0x28, 0x30

        /* F (nj x nl) = C (nj x nm) * D (nm x nl) */
        MATMUL  0x08, 0x20, 0x18, 0x50, 0x38, 0x40

        /* G (ni x nl) = E (ni x nj) * F (nj x nl) */
        MATMUL  0x00, 0x08, 0x18, 0x58, 0x48, 0x50

        vzeroupper

        addq    $0x88, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   mm3, .-mm3
