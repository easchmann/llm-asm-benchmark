/*
 * mm3:  G = (A*B) * (C*D)
 *
 *   A : ni x nk     B : nk x nj
 *   C : nj x nm     D : nm x nl
 *   E : ni x nj  (scratch, used for A*B)
 *   F : nj x nl  (scratch, used for C*D)
 *   G : ni x nl  (result)
 *
 * All matrices are stored row-major: element (i,j) of a matrix with c columns
 * lives at index i*c + j.
 *
 * Both intermediate products and the final product are computed as
 *
 *      Y[i, jb..jb+3] = sum_k  X[i,k] * R[k, jb..jb+3]
 *
 * i.e. an inner product over the reduction index with one AVX ymm accumulator
 * (4 doubles) per group of four output columns.  The accumulation is done in
 * increasing k order so the results match the scalar reference exactly.
 *
 * USV: rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E,
 *      8(%rsp)=A, 16=B, 24=F, 32=C, 40=D, 48=G.
 */

        .text
        .globl  mm3
        .type   mm3, @function

mm3:
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $0x80, %rsp

        /* ----- spill every argument into the local frame ------
         * frame (from %rsp):
         *   0x00 A   0x08 B   0x10 C   0x18 D   0x20 E   0x28 F   0x30 G
         *   0x38 ni  0x40 nj  0x48 nk  0x50 nl  0x58 nm
         * arguments left on the caller side of the frame: A..G at 0xA8..0xD0
         */
        movq    %rdi, 0x38(%rsp)                /* ni */
        movq    %rsi, 0x40(%rsp)                /* nj */
        movq    %rdx, 0x48(%rsp)                /* nk */
        movq    %rcx, 0x50(%rsp)                /* nl */
        movq    %r8,  0x58(%rsp)                /* nm */
        movq    %r9,  0x20(%rsp)                /* E  */
        movq    0xA8(%rsp), %rax
        movq    %rax, 0x00(%rsp)                /* A  */
        movq    0xB0(%rsp), %rax
        movq    %rax, 0x08(%rsp)                /* B  */
        movq    0xB8(%rsp), %rax
        movq    %rax, 0x28(%rsp)                /* F  */
        movq    0xC0(%rsp), %rax
        movq    %rax, 0x10(%rsp)                /* C  */
        movq    0xC8(%rsp), %rax
        movq    %rax, 0x18(%rsp)                /* D  */
        movq    0xD0(%rsp), %rax
        movq    %rax, 0x30(%rsp)                /* G  */

/* =====================================================================
 *  Phase 1 :  E = A * B          (ni x nk)*(nk x nj) -> E (ni x nj)
 *
 *  registers:
 *    r8  = nj   (column count of B and E)
 *   r14  = nk   (reduction length)
 *   r13  = nj*8 (row stride of B and E, bytes)
 *   r15  = nk*8 (row stride of A, bytes)
 *   r10  = A row base,  r11 = E row base
 *   r9   = i,  r12 = jb (column block)
 *   rax  = A pointer, rdx = B pointer, rcx/rsi = loop counters
 * ===================================================================== */
        movq    0x40(%rsp), %r8                 /* nj */
        movq    0x48(%rsp), %r14                /* nk */
        movq    %r8, %r13
        shlq    $3, %r13                        /* nj*8 */
        movq    %r14, %r15
        shlq    $3, %r15                        /* nk*8 */
        movq    0x00(%rsp), %r10                /* A row base */
        movq    0x20(%rsp), %r11                /* E row base */
        xorq    %r9, %r9                        /* i = 0 */

.Lp1_row:
        cmpq    0x38(%rsp), %r9                 /* i < ni ? */
        jae     .Lp1_end
        xorq    %r12, %r12                      /* jb = 0 */

.Lp1_jb:
        leaq    4(%r12), %rdi
        cmpq    %r8, %rdi                       /* jb + 4 <= nj ? */
        ja      .Lp1_jtail                      /* 0..3 columns left */

        vxorpd  %ymm0, %ymm0, %ymm0             /* acc = 0 */
        movq    %r10, %rax                      /* A row pointer */
        movq    0x08(%rsp), %rdx
        leaq    (%rdx,%r12,8), %rdx             /* B pointer */
        movq    %r14, %rcx
        movq    %rcx, %rsi
        andq    $3, %rsi                        /* nk & 3  (tail) */
        shrq    $2, %rcx                        /* nk >> 2 (main) */
        testq   %rcx, %rcx
        jz      .Lp1_ktail

.Lp1_k4:                                        /* 4 x unrolled over k */
        leaq    (%rdx,%r13,2), %rdi             /* B pointer of k+2 */
        vbroadcastsd    0(%rax), %ymm1
        vmovupd         0(%rdx), %ymm2
        vmulpd   %ymm1, %ymm2, %ymm2
        vaddpd   %ymm2, %ymm0, %ymm0
        vbroadcastsd    8(%rax), %ymm1
        vmovupd (%rdx,%r13,1), %ymm2
        vmulpd   %ymm1, %ymm2, %ymm2
        vaddpd   %ymm2, %ymm0, %ymm0
        vbroadcastsd   16(%rax), %ymm1
        vmovupd         0(%rdi), %ymm2
        vmulpd   %ymm1, %ymm2, %ymm2
        vaddpd   %ymm2, %ymm0, %ymm0
        vbroadcastsd   24(%rax), %ymm1
        vmovupd (%rdi,%r13,1), %ymm2
        vmulpd   %ymm1, %ymm2, %ymm2
        vaddpd   %ymm2, %ymm0, %ymm0
        addq    $32, %rax
        leaq    (%rdx,%r13,4), %rdx
        decq    %rcx
        jne     .Lp1_k4

.Lp1_ktail:
        testq   %rsi, %rsi
        je      .Lp1_kdone
.Lp1_kt1:
        vbroadcastsd    (%rax), %ymm1
        vmovupd (%rdx), %ymm2
        vmulpd   %ymm1, %ymm2, %ymm2
        vaddpd   %ymm2, %ymm0, %ymm0
        addq    $8, %rax
        addq    %r13, %rdx
        decq    %rsi
        jne     .Lp1_kt1
.Lp1_kdone:
        vmovupd %ymm0, (%r11,%r12,8)            /* E[i, jb..jb+3] */
        addq    $4, %r12
        jmp     .Lp1_jb

.Lp1_jtail:                                     /* scalar columns */
        cmpq    %r8, %r12
        jae     .Lp1_nextrow
        vxorps  %xmm0, %xmm0, %xmm0
        movq    %r10, %rax
        movq    0x08(%rsp), %rdx
        leaq    (%rdx,%r12,8), %rdx
        movq    %r14, %rsi
        testq   %rsi, %rsi
        je      .Lp1_jsp
.Lp1_jsk:
        vmovsd   (%rax), %xmm1
        vmulsd   (%rdx), %xmm1, %xmm1
        vaddsd   %xmm1, %xmm0, %xmm0
        addq    $8, %rax
        addq    %r13, %rdx
        decq    %rsi
        jne     .Lp1_jsk
.Lp1_jsp:
        vmovsd  %xmm0, (%r11,%r12,8)
        incq    %r12
        jmp     .Lp1_jtail

.Lp1_nextrow:
        addq    %r15, %r10                      /* next A row */
        addq    %r13, %r11                      /* next E row */
        incq    %r9
        jmp     .Lp1_row
.Lp1_end:

/* =====================================================================
 *  Phase 2 :  F = C * D          (nj x nm)*(nm x nl) -> F (nj x nl)
 *
 *    r8  = nl (columns), r14 = nm (reduction)
 *   r13  = nl*8 (D/F row stride), r15 = nm*8 (C row stride)
 *   r10  = C row base, r11 = F row base, r9 = j
 * ===================================================================== */
        movq    0x50(%rsp), %r8                 /* nl */
        movq    0x58(%rsp), %r14                /* nm */
        movq    %r8, %r13
        shlq    $3, %r13                        /* nl*8 */
        movq    %r14, %r15
        shlq    $3, %r15                        /* nm*8 */
        movq    0x10(%rsp), %r10                /* C row base */
        movq    0x28(%rsp), %r11                /* F row base */
        xorq    %r9, %r9                        /* j = 0 */

.Lp2_row:
        cmpq    0x40(%rsp), %r9                 /* j < nj ? */
        jae     .Lp2_end
        xorq    %r12, %r12                      /* lb = 0 */

.Lp2_lb:
        leaq    4(%r12), %rdi
        cmpq    %r8, %rdi                       /* lb + 4 <= nl ? */
        ja      .Lp2_ltail

        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r10, %rax                      /* C row pointer */
        movq    0x18(%rsp), %rdx
        leaq    (%rdx,%r12,8), %rdx             /* D pointer */
        movq    %r14, %rcx
        movq    %rcx, %rsi
        andq    $3, %rsi
        shrq    $2, %rcx
        testq   %rcx, %rcx
        jz      .Lp2_mtail

.Lp2_m4:
        leaq    (%rdx,%r13,2), %rdi
        vbroadcastsd    0(%rax), %ymm1
        vmovupd         0(%rdx), %ymm2
        vmulpd   %ymm1, %ymm2, %ymm2
        vaddpd   %ymm2, %ymm0, %ymm0
        vbroadcastsd    8(%rax), %ymm1
        vmovupd (%rdx,%r13,1), %ymm2
        vmulpd   %ymm1, %ymm2, %ymm2
        vaddpd   %ymm2, %ymm0, %ymm0
        vbroadcastsd   16(%rax), %ymm1
        vmovupd         0(%rdi), %ymm2
        vmulpd   %ymm1, %ymm2, %ymm2
        vaddpd   %ymm2, %ymm0, %ymm0
        vbroadcastsd   24(%rax), %ymm1
        vmovupd (%rdi,%r13,1), %ymm2
        vmulpd   %ymm1, %ymm2, %ymm2
        vaddpd   %ymm2, %ymm0, %ymm0
        addq    $32, %rax
        leaq    (%rdx,%r13,4), %rdx
        decq    %rcx
        jne     .Lp2_m4

.Lp2_mtail:
        testq   %rsi, %rsi
        je      .Lp2_mdone
.Lp2_mt1:
        vbroadcastsd    (%rax), %ymm1
        vmovupd (%rdx), %ymm2
        vmulpd   %ymm1, %ymm2, %ymm2
        vaddpd   %ymm2, %ymm0, %ymm0
        addq    $8, %rax
        addq    %r13, %rdx
        decq    %rsi
        jne     .Lp2_mt1
.Lp2_mdone:
        vmovupd %ymm0, (%r11,%r12,8)            /* F[j, lb..lb+3] */
        addq    $4, %r12
        jmp     .Lp2_lb

.Lp2_ltail:
        cmpq    %r8, %r12
        jae     .Lp2_nextrow
        vxorps  %xmm0, %xmm0, %xmm0
        movq    %r10, %rax
        movq    0x18(%rsp), %rdx
        leaq    (%rdx,%r12,8), %rdx
        movq    %r14, %rsi
        testq   %rsi, %rsi
        je      .Lp2_lsp
.Lp2_lsk:
        vmovsd   (%rax), %xmm1
        vmulsd   (%rdx), %xmm1, %xmm1
        vaddsd   %xmm1, %xmm0, %xmm0
        addq    $8, %rax
        addq    %r13, %rdx
        decq    %rsi
        jne     .Lp2_lsk
.Lp2_lsp:
        vmovsd  %xmm0, (%r11,%r12,8)
        incq    %r12
        jmp     .Lp2_ltail

.Lp2_nextrow:
        addq    %r15, %r10                      /* next C row */
        addq    %r13, %r11                      /* next F row */
        incq    %r9
        jmp     .Lp2_row
.Lp2_end:

/* =====================================================================
 *  Phase 3 :  G = E * F          (ni x nj)*(nj x nl) -> G (ni x nl)
 *
 *    r8  = nl (columns), r14 = nj (reduction)
 *   r13  = nl*8 (F/G row stride), r15 = nj*8 (E row stride)
 *   r10  = E row base, r11 = G row base, r9 = i
 * ===================================================================== */
        movq    0x50(%rsp), %r8                 /* nl */
        movq    0x40(%rsp), %r14                /* nj */
        movq    %r8, %r13
        shlq    $3, %r13                        /* nl*8 */
        movq    %r14, %r15
        shlq    $3, %r15                        /* nj*8 */
        movq    0x20(%rsp), %r10                /* E row base */
        movq    0x30(%rsp), %r11                /* G row base */
        xorq    %r9, %r9                        /* i = 0 */

.Lp3_row:
        cmpq    0x38(%rsp), %r9                 /* i < ni ? */
        jae     .Lp3_end
        xorq    %r12, %r12                      /* lb = 0 */

.Lp3_lb:
        leaq    4(%r12), %rdi
        cmpq    %r8, %rdi                       /* lb + 4 <= nl ? */
        ja      .Lp3_ltail

        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r10, %rax                      /* E row pointer */
        movq    0x28(%rsp), %rdx
        leaq    (%rdx,%r12,8), %rdx             /* F pointer */
        movq    %r14, %rcx
        movq    %rcx, %rsi
        andq    $3, %rsi
        shrq    $2, %rcx
        testq   %rcx, %rcx
        jz      .Lp3_ktail

.Lp3_k4:
        leaq    (%rdx,%r13,2), %rdi
        vbroadcastsd    0(%rax), %ymm1
        vmovupd         0(%rdx), %ymm2
        vmulpd   %ymm1, %ymm2, %ymm2
        vaddpd   %ymm2, %ymm0, %ymm0
        vbroadcastsd    8(%rax), %ymm1
        vmovupd (%rdx,%r13,1), %ymm2
        vmulpd   %ymm1, %ymm2, %ymm2
        vaddpd   %ymm2, %ymm0, %ymm0
        vbroadcastsd   16(%rax), %ymm1
        vmovupd         0(%rdi), %ymm2
        vmulpd   %ymm1, %ymm2, %ymm2
        vaddpd   %ymm2, %ymm0, %ymm0
        vbroadcastsd   24(%rax), %ymm1
        vmovupd (%rdi,%r13,1), %ymm2
        vmulpd   %ymm1, %ymm2, %ymm2
        vaddpd   %ymm2, %ymm0, %ymm0
        addq    $32, %rax
        leaq    (%rdx,%r13,4), %rdx
        decq    %rcx
        jne     .Lp3_k4

.Lp3_ktail:
        testq   %rsi, %rsi
        je      .Lp3_kdone
.Lp3_kt1:
        vbroadcastsd    (%rax), %ymm1
        vmovupd (%rdx), %ymm2
        vmulpd   %ymm1, %ymm2, %ymm2
        vaddpd   %ymm2, %ymm0, %ymm0
        addq    $8, %rax
        addq    %r13, %rdx
        decq    %rsi
        jne     .Lp3_kt1
.Lp3_kdone:
        vmovupd %ymm0, (%r11,%r12,8)            /* G[i, lb..lb+3] */
        addq    $4, %r12
        jmp     .Lp3_lb

.Lp3_ltail:
        cmpq    %r8, %r12
        jae     .Lp3_nextrow
        vxorps  %xmm0, %xmm0, %xmm0
        movq    %r10, %rax
        movq    0x28(%rsp), %rdx
        leaq    (%rdx,%r12,8), %rdx
        movq    %r14, %rsi
        testq   %rsi, %rsi
        je      .Lp3_lsp
.Lp3_lsk:
        vmovsd   (%rax), %xmm1
        vmulsd   (%rdx), %xmm1, %xmm1
        vaddsd   %xmm1, %xmm0, %xmm0
        addq    $8, %rax
        addq    %r13, %rdx
        decq    %rsi
        jne     .Lp3_lsk
.Lp3_lsp:
        vmovsd  %xmm0, (%r11,%r12,8)
        incq    %r12
        jmp     .Lp3_ltail

.Lp3_nextrow:
        addq    %r15, %r10                      /* next E row */
        addq    %r13, %r11                      /* next G row */
        incq    %r9
        jmp     .Lp3_row
.Lp3_end:

        vzeroupper
        addq    $0x80, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        ret

        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
