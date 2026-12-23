/*
 * mm3(ni, nj, nk, nl, nm, E, A, B, F, C, D, G)
 *
 * Row-major matrix products (sizes are runtime arguments, all >= 1):
 *     E (ni x nj) = A (ni x nk) * B (nk x nj)      written first
 *     F (nj x nl) = C (nj x nm) * D (nm x nl)      written second
 *     G (ni x nl) = E (ni x nj) * F (nj x nl)      written last
 *
 * E and F are scratch space (their final contents are not checked), G is
 * output only.  No array overlaps another, no other function is called.
 *
 * All three products use the same generic kernel
 *     X (p x t) = U (p x q) * V (q x t)
 * with row-major layout:
 *     U row stride = 8*q bytes, V row stride = 8*t bytes, X row stride = 8*t.
 *
 * Register map of the kernel:
 *   rbx  = i (row counter)         rdi = p
 *   rbp  = t                       rsi = q
 *   rcx  = 8*q (U row stride)      rdx = 8*t (V/X row stride, bytes)
 *   r10  = 8*(t & ~3)  (byte offset where the 4-column blocks stop)
 *   r11  = base pointer of V
 *   r12  = pointer to X[i][0] of the current row
 *   r13  = pointer to U[i][0] of the current row
 *   r14  = Uk  (cursor over U[i][k], reset to r13 in every block, +8 per k)
 *   r15  = Vk  (cursor over V[k][jb], reset to r11+r9 in every block, +8t per k)
 *   r9   = jb  (byte offset of the current 4-column block in the row)
 *   rax  = k counter
 *
 *   ymm2 = accumulator (4 doubles), ymm0 = broadcast of U[i][k],
 *   ymm1 = 4 doubles from V.  The 2-column tail uses the low xmm halves of
 *   the same registers (vbroadcastsd only broadcasts to ymm in AVX, so it is
 *   used with a ymm destination and its low 128 bits feed the xmm ops).  The
 *   1-column tail is pure scalar SSE2/AVX ops.  All memory references are
 *   unaligned moves, no alignment is assumed.  No FMA, so the accumulation
 *   order (and hence the rounding) matches a straightforward scalar reference.
 */

        .text
        .p2align 4
        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $128, %rsp

        /*
         * Move every argument into the local frame so that all GPRs are free
         * scratch afterwards.  After 6 pushes (48 bytes) + 128 bytes the
         * caller's stack arguments are at rsp+184..rsp+224:
         *   184 = A, 192 = B, 200 = F, 208 = C, 216 = D, 224 = G.
         *
         * Frame layout (offsets from rsp):
         *   0=ni  8=nj  16=nk  24=nl  32=nm  40=E
         *   48=A  56=B  64=C   72=D   80=F   88=G
         */
        movq    %rdi,   0(%rsp)                 /* ni */
        movq    %rsi,   8(%rsp)                 /* nj */
        movq    %rdx,  16(%rsp)                 /* nk */
        movq    %rcx,  24(%rsp)                 /* nl */
        movq    %r8 ,  32(%rsp)                 /* nm */
        movq    %r9 ,  40(%rsp)                 /* E  */
        movq    184(%rsp), %rax                 /* A  */
        movq    %rax,  48(%rsp)
        movq    192(%rsp), %rax                 /* B  */
        movq    %rax,  56(%rsp)
        movq    208(%rsp), %rax                 /* C  */
        movq    %rax,  64(%rsp)
        movq    216(%rsp), %rax                 /* D  */
        movq    %rax,  72(%rsp)
        movq    200(%rsp), %rax                 /* F  */
        movq    %rax,  80(%rsp)
        movq    224(%rsp), %rax                 /* G  */
        movq    %rax,  88(%rsp)

        /* ===========================================================
         * pass 1 :  E = A * B      p = ni, q = nk, t = nj
         * =========================================================== */
        movq     0(%rsp), %rdi                  /* p = ni */
        movq    16(%rsp), %rsi                  /* q = nk */
        movq     8(%rsp), %rbp                  /* t = nj */
        movq    48(%rsp), %r13                  /* Urow   = A */
        movq    56(%rsp), %r11                  /* Vbase  = B */
        movq    40(%rsp), %r12                  /* Xrow   = E */
        movq    %rsi, %rcx
        shlq    $3, %rcx                        /* rcx = 8*q */
        movq    %rbp, %rdx
        shlq    $3, %rdx                        /* rdx = 8*t */
        movq    %rbp, %r10
        andq    $-4, %r10
        shlq    $3, %r10                        /* r10 = 8*(t & ~3) */
        xorq    %rbx, %rbx                      /* i = 0 */

.L1_rows:
        xorq    %r9, %r9                        /* jb = 0 */
.L1_cols:
        cmpq    %r10, %r9                       /* while (jb < 8*(t&~3)) */
        jae     .L1_cols_end
        movq    %r13, %r14                      /* Uk = Urow                <-- per block */
        vxorpd  %ymm2, %ymm2, %ymm2             /* acc = 0 */
        leaq    (%r11,%r9), %r15                /* Vk = Vbase + jb */
        xorq    %rax, %rax                      /* k = 0 */
.L1_k:
        vbroadcastsd (%r14), %ymm0              /* broadcast U[i][k] */
        vmovupd (%r15), %ymm1                   /* V[k][jb .. jb+3] */
        vmulpd  %ymm1, %ymm0, %ymm1
        vaddpd  %ymm1, %ymm2, %ymm2
        addq    $8, %r14                        /* next k in the U row */
        addq    %rdx, %r15                      /* next row of V */
        incq    %rax
        cmpq    %rsi, %rax
        jb      .L1_k
        vmovupd %ymm2, (%r12,%r9)               /* X[i][jb .. jb+3] */
        addq    $32, %r9
        jmp     .L1_cols

.L1_cols_end:
        movq    %rbp, %rax
        andq    $3, %rax                        /* remaining columns 0..3 */
        cmpq    $2, %rax
        jb      .L1_tail1
        vxorpd  %xmm2, %xmm2, %xmm2             /* 2 column tail */
        movq    %r13, %r14
        leaq    (%r11,%r10), %r15
        xorq    %rax, %rax
.L1_k2:
        vbroadcastsd (%r14), %ymm0              /* ymm0 = [x x x x], xmm0 = [x x] */
        vmovupd (%r15), %xmm1
        vmulpd  %xmm1, %xmm0, %xmm1
        vaddpd  %xmm1, %xmm2, %xmm2
        addq    $8, %r14
        addq    %rdx, %r15
        incq    %rax
        cmpq    %rsi, %rax
        jb      .L1_k2
        vmovupd %xmm2, (%r12,%r10)

.L1_tail1:
        testq   $1, %rbp                        /* odd number of columns -> 1 left */
        jz      .L1_next
        vxorpd  %xmm0, %xmm0, %xmm0             /* 1 column tail: column t-1 */
        movq    %r13, %r14
        leaq    -8(%r11,%rdx), %r15             /* Vk = &V[0][t-1] */
        xorq    %rax, %rax
.L1_k1:
        vmovsd  (%r15), %xmm1
        vmulsd  (%r14), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %r14
        addq    %rdx, %r15
        incq    %rax
        cmpq    %rsi, %rax
        jb      .L1_k1
        vmovsd  %xmm0, -8(%r12,%rdx)            /* X[i][t-1] */

.L1_next:
        addq    %rcx, %r13                      /* Urow += 8*q */
        addq    %rdx, %r12                      /* Xrow += 8*t */
        incq    %rbx
        cmpq    %rdi, %rbx
        jb      .L1_rows

        /* ===========================================================
         * pass 2 :  F = C * D      p = nj, q = nm, t = nl
         * =========================================================== */
        movq     8(%rsp), %rdi                  /* p = nj */
        movq    32(%rsp), %rsi                  /* q = nm */
        movq    24(%rsp), %rbp                  /* t = nl */
        movq    64(%rsp), %r13                  /* Urow   = C */
        movq    72(%rsp), %r11                  /* Vbase  = D */
        movq    80(%rsp), %r12                  /* Xrow   = F */
        movq    %rsi, %rcx
        shlq    $3, %rcx
        movq    %rbp, %rdx
        shlq    $3, %rdx
        movq    %rbp, %r10
        andq    $-4, %r10
        shlq    $3, %r10
        xorq    %rbx, %rbx

.L2_rows:
        xorq    %r9, %r9
.L2_cols:
        cmpq    %r10, %r9
        jae     .L2_cols_end
        movq    %r13, %r14
        vxorpd  %ymm2, %ymm2, %ymm2
        leaq    (%r11,%r9), %r15
        xorq    %rax, %rax
.L2_k:
        vbroadcastsd (%r14), %ymm0
        vmovupd (%r15), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm1
        vaddpd  %ymm1, %ymm2, %ymm2
        addq    $8, %r14
        addq    %rdx, %r15
        incq    %rax
        cmpq    %rsi, %rax
        jb      .L2_k
        vmovupd %ymm2, (%r12,%r9)
        addq    $32, %r9
        jmp     .L2_cols

.L2_cols_end:
        movq    %rbp, %rax
        andq    $3, %rax
        cmpq    $2, %rax
        jb      .L2_tail1
        vxorpd  %xmm2, %xmm2, %xmm2
        movq    %r13, %r14
        leaq    (%r11,%r10), %r15
        xorq    %rax, %rax
.L2_k2:
        vbroadcastsd (%r14), %ymm0
        vmovupd (%r15), %xmm1
        vmulpd  %xmm1, %xmm0, %xmm1
        vaddpd  %xmm1, %xmm2, %xmm2
        addq    $8, %r14
        addq    %rdx, %r15
        incq    %rax
        cmpq    %rsi, %rax
        jb      .L2_k2
        vmovupd %xmm2, (%r12,%r10)

.L2_tail1:
        testq   $1, %rbp
        jz      .L2_next
        vxorpd  %xmm0, %xmm0, %xmm0
        movq    %r13, %r14
        leaq    -8(%r11,%rdx), %r15
        xorq    %rax, %rax
.L2_k1:
        vmovsd  (%r15), %xmm1
        vmulsd  (%r14), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %r14
        addq    %rdx, %r15
        incq    %rax
        cmpq    %rsi, %rax
        jb      .L2_k1
        vmovsd  %xmm0, -8(%r12,%rdx)

.L2_next:
        addq    %rcx, %r13
        addq    %rdx, %r12
        incq    %rbx
        cmpq    %rdi, %rbx
        jb      .L2_rows

        /* ===========================================================
         * pass 3 :  G = E * F      p = ni, q = nj, t = nl
         * =========================================================== */
        movq     0(%rsp), %rdi                  /* p = ni */
        movq     8(%rsp), %rsi                  /* q = nj */
        movq    24(%rsp), %rbp                  /* t = nl */
        movq    40(%rsp), %r13                  /* Urow   = E */
        movq    80(%rsp), %r11                  /* Vbase  = F */
        movq    88(%rsp), %r12                  /* Xrow   = G */
        movq    %rsi, %rcx
        shlq    $3, %rcx
        movq    %rbp, %rdx
        shlq    $3, %rdx
        movq    %rbp, %r10
        andq    $-4, %r10
        shlq    $3, %r10
        xorq    %rbx, %rbx

.L3_rows:
        xorq    %r9, %r9
.L3_cols:
        cmpq    %r10, %r9
        jae     .L3_cols_end
        movq    %r13, %r14
        vxorpd  %ymm2, %ymm2, %ymm2
        leaq    (%r11,%r9), %r15
        xorq    %rax, %rax
.L3_k:
        vbroadcastsd (%r14), %ymm0
        vmovupd (%r15), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm1
        vaddpd  %ymm1, %ymm2, %ymm2
        addq    $8, %r14
        addq    %rdx, %r15
        incq    %rax
        cmpq    %rsi, %rax
        jb      .L3_k
        vmovupd %ymm2, (%r12,%r9)
        addq    $32, %r9
        jmp     .L3_cols

.L3_cols_end:
        movq    %rbp, %rax
        andq    $3, %rax
        cmpq    $2, %rax
        jb      .L3_tail1
        vxorpd  %xmm2, %xmm2, %xmm2
        movq    %r13, %r14
        leaq    (%r11,%r10), %r15
        xorq    %rax, %rax
.L3_k2:
        vbroadcastsd (%r14), %ymm0
        vmovupd (%r15), %xmm1
        vmulpd  %xmm1, %xmm0, %xmm1
        vaddpd  %xmm1, %xmm2, %xmm2
        addq    $8, %r14
        addq    %rdx, %r15
        incq    %rax
        cmpq    %rsi, %rax
        jb      .L3_k2
        vmovupd %xmm2, (%r12,%r10)

.L3_tail1:
        testq   $1, %rbp
        jz      .L3_next
        vxorpd  %xmm0, %xmm0, %xmm0
        movq    %r13, %r14
        leaq    -8(%r11,%rdx), %r15
        xorq    %rax, %rax
.L3_k1:
        vmovsd  (%r15), %xmm1
        vmulsd  (%r14), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %r14
        addq    %rdx, %r15
        incq    %rax
        cmpq    %rsi, %rax
        jb      .L3_k1
        vmovsd  %xmm0, -8(%r12,%rdx)

.L3_next:
        addq    %rcx, %r13
        addq    %rdx, %r12
        incq    %rbx
        cmpq    %rdi, %rbx
        jb      .L3_rows

        /* ---------------- epilogue ---------------- */
        addq    $128, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        vzeroupper
        ret
        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
