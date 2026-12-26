/* ------------------------------------------------------------------
 * mm3 - chained matrix multiplication
 *
 *   E (ni x nj) = A (ni x nk) * B (nk x nj)
 *   F (nj x nl) = C (nj x nm) * D (nm x nl)
 *   G (ni x nl) = E (ni x nj) * F (nj x nl)
 *
 * All matrices are row-major.
 *
 * Implementations notes:
 *   - AVX/AVX2 only (no FMA, no AVX-512), no external calls at all.
 *   - The inner accumulation runs k = 0 .. q-1 with a plain multiply
 *     followed by an add, exactly like the reference loops, so the
 *     results are bit-identical to the scalar reference.
 *   - Output columns are produced in contiguous blocks of 16
 *     (4 x ymm), then 4 (1 x ymm), then 2 (1 x xmm) and finally 1
 *     scalar column, so no data outside the matrices is ever touched.
 * ------------------------------------------------------------------ */

        .text

/* ------------------------------------------------------------------
 * MATMUL P, Q, R, XB, YB, ZB
 *
 *   X (p x r) = Y (p x q) * Z (q x r)          (row-major)
 *
 * P, Q, R, XB, YB, ZB are stack-frame offsets holding p, q, r and the
 * base pointers of X, Y and Z.
 *
 * Registers:
 *   r12 = p        r13 = q        r14 = r
 *   r15 = r*8 (row step of X and Z)      rbx = q*8 (row step of Y)
 *   rbp = Z base        rdi = current X row        rsi = current Y row
 *   rax = i (row counter)   r10 = jb (first column of the block)
 *   r11 = loop bound (columns processed by the current stage)
 *   r8 = Y[i][k] walk       r9 = Z[k][jb] walk      rdx = X[i][jb]
 *   rcx = loop counter      ymm/xmm0..5 = scratch
 * ------------------------------------------------------------------ */
        .macro  MATMUL P, Q, R, XB, YB, ZB

        movq    \P(%rsp),  %r12              /* p                       */
        movq    \Q(%rsp),  %r13              /* q                       */
        movq    \R(%rsp),  %r14              /* r                       */
        movq    \XB(%rsp), %rdi              /* current X row           */
        movq    \YB(%rsp), %rsi              /* current Y row           */
        movq    \ZB(%rsp), %rbp              /* Z base                  */
        movq    %r14, %r15
        shlq    $3, %r15                     /* r*8                     */
        movq    %r13, %rbx
        shlq    $3, %rbx                     /* q*8                     */
        xorl    %eax, %eax                   /* i = 0                   */

/* ---- output row ---------------------------------------------- */
.Lrow\@:
        xorl    %r10d, %r10d                 /* jb = 0                  */
        movq    %r14, %r11
        andq    $-16, %r11                   /* 16-column stage bound   */

/* ---- 16 columns (4 x ymm) ------------------------------------ */
.L16\@:
        cmpq    %r11, %r10
        jae     .L4\@

        leaq    (%rbp,%r10,8), %r9           /* &Z[0][jb]               */
        leaq    (%rdi,%r10,8), %rdx          /* &X[i][jb]               */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        movq    %r13, %rcx
        negq    %rcx                         /* counter = -q            */
        movq    %rsi, %r8                    /* walk along Y[i][k]      */

.Lk16\@:
        vbroadcastsd (%r8), %ymm4            /* Y[i][k]                 */
        addq    $8, %r8

        vmovupd (%r9), %ymm5                 /* Z[k][jb .. jb+3]        */
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0

        vmovupd 32(%r9), %ymm5               /* Z[k][jb+4 .. jb+7]      */
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1

        vmovupd 64(%r9), %ymm5               /* Z[k][jb+8 .. jb+11]     */
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2

        vmovupd 96(%r9), %ymm5               /* Z[k][jb+12 .. jb+15]    */
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3

        addq    %r15, %r9                    /* next row of Z           */
        incq    %rcx
        jnz     .Lk16\@

        vmovupd %ymm0,      (%rdx)
        vmovupd %ymm1, 32(%rdx)
        vmovupd %ymm2, 64(%rdx)
        vmovupd %ymm3, 96(%rdx)

        addq    $16, %r10
        jmp     .L16\@

/* ---- 4 columns (1 x ymm) ------------------------------------- */
.L4\@:
        movq    %r14, %r11
        andq    $-4, %r11                    /* 4-column stage bound    */

.L4L\@:
        cmpq    %r11, %r10
        jae     .L2\@

        leaq    (%rbp,%r10,8), %r9
        leaq    (%rdi,%r10,8), %rdx
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r13, %rcx
        negq    %rcx
        movq    %rsi, %r8

.Lk4\@:
        vbroadcastsd (%r8), %ymm4
        addq    $8, %r8

        vmovupd (%r9), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0

        addq    %r15, %r9
        incq    %rcx
        jnz     .Lk4\@

        vmovupd %ymm0, (%rdx)
        addq    $4, %r10
        jmp     .L4L\@

/* ---- 2 columns (1 x xmm) ------------------------------------- */
.L2\@:
        movq    %r14, %r11
        andq    $-2, %r11                    /* 2-column stage bound    */

.L2L\@:
        cmpq    %r11, %r10
        jae     .L1\@

        leaq    (%rbp,%r10,8), %r9
        leaq    (%rdi,%r10,8), %rdx
        vxorpd  %xmm0, %xmm0, %xmm0
        movq    %r13, %rcx
        negq    %rcx
        movq    %rsi, %r8

.Lk2\@:
        vmovddup (%r8), %xmm4                /* Y[i][k] duplicated      */
        addq    $8, %r8

        vmovupd (%r9), %xmm5
        vmulpd  %xmm4, %xmm5, %xmm5
        vaddpd  %xmm5, %xmm0, %xmm0

        addq    %r15, %r9
        incq    %rcx
        jnz     .Lk2\@

        vmovupd %xmm0, (%rdx)
        addq    $2, %r10
        jmp     .L2L\@

/* ---- last single column -------------------------------------- */
.L1\@:
        cmpq    %r14, %r10
        jae     .Ln\@

        leaq    (%rbp,%r10,8), %r9
        leaq    (%rdi,%r10,8), %rdx
        vxorpd  %xmm0, %xmm0, %xmm0
        movq    %r13, %rcx
        negq    %rcx
        movq    %rsi, %r8

.Lk1\@:
        vmovsd  (%r8), %xmm4
        addq    $8, %r8
        vmovsd  (%r9), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm0, %xmm0

        addq    %r15, %r9
        incq    %rcx
        jnz     .Lk1\@

        vmovsd  %xmm0, (%rdx)
        incq    %r10
        jmp     .L1\@

/* ---- next row ------------------------------------------------ */
.Ln\@:
        addq    %r15, %rdi                   /* next row of X           */
        addq    %rbx, %rsi                   /* next row of Y           */
        incq    %rax
        cmpq    %r12, %rax
        jb      .Lrow\@

        .endm

/* ==================================================================
 * mm3
 *
 * Layout of the local stack frame (all slots are 8 bytes):
 *   0x00 ni   0x08 nj   0x10 nk   0x18 nl   0x20 nm
 *   0x28 A    0x30 B    0x38 C    0x40 D    0x48 E
 *   0x50 F    0x58 G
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

        subq    $0x88, %rsp                  /* 16-byte aligned frame   */

        /* arguments passed in registers */
        movq    %rdi, 0x00(%rsp)             /* ni */
        movq    %rsi, 0x08(%rsp)             /* nj */
        movq    %rdx, 0x10(%rsp)             /* nk */
        movq    %rcx, 0x18(%rsp)             /* nl */
        movq    %r8,  0x20(%rsp)             /* nm */
        movq    %r9,  0x48(%rsp)             /* E  */

        /* arguments passed on the stack */
        movq    0xC0(%rsp), %rax             /* A */
        movq    %rax, 0x28(%rsp)
        movq    0xC8(%rsp), %rax             /* B */
        movq    %rax, 0x30(%rsp)
        movq    0xD0(%rsp), %rax             /* F */
        movq    %rax, 0x50(%rsp)
        movq    0xD8(%rsp), %rax             /* C */
        movq    %rax, 0x38(%rsp)
        movq    0xE0(%rsp), %rax             /* D */
        movq    %rax, 0x40(%rsp)
        movq    0xE8(%rsp), %rax             /* G */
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
