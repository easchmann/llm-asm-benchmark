/*
 * mm3(long ni, long nj, long nk, long nl, long nm,
 *     double *E, const double *A, const double *B,
 *     double *F, const double *C, const double *D,
 *     double *G)
 *
 *     E = A * B     A : ni x nk   B : nk x nj   E : ni x nj
 *     F = C * D     C : nj x nm   D : nm x nl   F : nj x nl
 *     G = E * F     E : ni x nj   F : nj x nl   G : ni x nl
 *
 * All matrices are row-major arrays of doubles (8 bytes each).
 *
 * System V AMD64 ABI:
 *     %rdi ni   %rsi nj   %rdx nk   %rcx nl   %r8 nm   %r9 E
 *     8(%rsp) A   16(%rsp) B   24(%rsp) F
 *     32(%rsp) C   40(%rsp) D   48(%rsp) G
 *
 * Stack frame after the prologue (offsets from %rsp):
 *     0 : ni      8 : nj     16 : nk     24 : nl    32 : nm   40 : E
 *    48 : A      56 : B      64 : F      72 : C     80 : D    88 : G
 *    96 : nr    104 : m     112 : n     120 : L    128 : R   136 : O
 *   144 : stride (n*8)  152 : ncol8 (n&~7)  160 : nrow4 (nr&~3)  168 : mrow (m*8)
 *   176 : #row blocks   184 : i    192 : j    200 : i_end   208 : j_end
 *   224 : O row cursor  232 : L row cursor
 *
 * Incoming stack arguments live at 312..352(%rsp) after the prologue.
 *
 * Kernel: O(nr x n) = L(nr x m) * R(m x n).  Full 4 x 8 blocks are handled
 * by an accumulator micro kernel (accumulated over p = 0 .. m-1 in order, so
 * the result is bit-for-bit identical to the naive dot-product loop); the
 * remaining rows / columns are computed by scalar dot products.
 *
 * Entry registers for MMPROD: r12 = nr, r14 = m, r13 = n,
 *                             rbx = L,   rbp = R, r15 = O.
 */

        .macro  MMPROD
        movq    %r12, 96(%rsp)          /* nr                       */
        movq    %r14, 104(%rsp)         /* m                        */
        movq    %r13, 112(%rsp)         /* n                        */
        movq    %rbx, 120(%rsp)         /* L                        */
        movq    %rbp, 128(%rsp)         /* R                        */
        movq    %r15, 136(%rsp)         /* O                        */

        movq    112(%rsp), %rax
        leaq    0(,%rax,8), %r9         /* r9 = row stride = n*8    */
        movq    %r9, 144(%rsp)
        movq    %rax, %rcx
        andq    $-8, %rcx
        movq    %rcx, 152(%rsp)         /* ncol8 = n & ~7           */
        movq    96(%rsp), %rax
        shrq    $2, %rax
        movq    %rax, 176(%rsp)         /* blocks = nr / 4          */
        movq    %rax, %rcx
        shlq    $2, %rcx
        movq    %rcx, 160(%rsp)         /* nrow4 = blocks * 4       */
        movq    104(%rsp), %rax
        shlq    $3, %rax
        movq    %rax, 168(%rsp)         /* mrow = m * 8             */

        /* ---------- fast path: 4 rows x 8 columns blocks ---------- */
        movq    176(%rsp), %rax
        testq   %rax, %rax
        jz      .Lmm_skip\@

        movq    120(%rsp), %r13         /* L row cursor             */
        movq    136(%rsp), %r12         /* O row cursor             */
.Lmm_block\@:
        xorq    %r14, %r14              /* jb = 0 (column offset)   */
.Lmm_col\@:
        cmpq    152(%rsp), %r14         /* jb >= ncol8 ?            */
        jae     .Lmm_colend\@

        /* micro kernel: 4 rows x 8 columns, accumulate over p      */
        movq    168(%rsp), %rax         /* mrow                     */
        movq    %r13, %rdi              /* &L(i+0,0)                */
        leaq    (%r13,%rax), %r8        /* &L(i+1,0)                */
        leaq    (%r13,%rax,2), %r10     /* &L(i+2,0)                */
        leaq    (%r8,%rax,2), %r11      /* &L(i+3,0)                */
        leaq    (%r12,%r14,8), %rbx     /* &O(i+0,jb)               */
        leaq    (%rbx,%r9), %rcx        /* &O(i+1,jb)               */
        leaq    (%rcx,%r9), %rdx        /* &O(i+2,jb)               */
        leaq    (%rdx,%r9), %rsi        /* &O(i+3,jb)               */
        movq    128(%rsp), %rbp
        leaq    (%rbp,%r14,8), %rbp     /* &R(0,jb)                 */

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7

        xorq    %rax, %rax              /* p = 0                    */
.Lmm_p\@:
        cmpq    104(%rsp), %rax         /* p >= m ?                 */
        jae     .Lmm_pe\@

        vbroadcastsd (%rdi), %ymm8      /* L(i+0,p)                 */
        vbroadcastsd (%r8), %ymm9       /* L(i+1,p)                 */
        vbroadcastsd (%r10), %ymm10     /* L(i+2,p)                 */
        vbroadcastsd (%r11), %ymm11     /* L(i+3,p)                 */
        vmovupd (%rbp), %ymm12          /* R(p,jb .. jb+3)          */
        vmovupd 32(%rbp), %ymm13        /* R(p,jb+4 .. jb+7)        */

        vmulpd  %ymm12, %ymm8, %ymm14
        vaddpd  %ymm14, %ymm0, %ymm0
        vmulpd  %ymm13, %ymm8, %ymm15
        vaddpd  %ymm15, %ymm1, %ymm1

        vmulpd  %ymm12, %ymm9, %ymm14
        vaddpd  %ymm14, %ymm2, %ymm2
        vmulpd  %ymm13, %ymm9, %ymm15
        vaddpd  %ymm15, %ymm3, %ymm3

        vmulpd  %ymm12, %ymm10, %ymm14
        vaddpd  %ymm14, %ymm4, %ymm4
        vmulpd  %ymm13, %ymm10, %ymm15
        vaddpd  %ymm15, %ymm5, %ymm5

        vmulpd  %ymm12, %ymm11, %ymm14
        vaddpd  %ymm14, %ymm6, %ymm6
        vmulpd  %ymm13, %ymm11, %ymm15
        vaddpd  %ymm15, %ymm7, %ymm7

        addq    $8, %rdi
        addq    $8, %r8
        addq    $8, %r10
        addq    $8, %r11
        addq    %r9, %rbp
        incq    %rax
        jmp     .Lmm_p\@
.Lmm_pe\@:
        vmovupd %ymm0, (%rbx)
        vmovupd %ymm1, 32(%rbx)
        vmovupd %ymm2, (%rcx)
        vmovupd %ymm3, 32(%rcx)
        vmovupd %ymm4, (%rdx)
        vmovupd %ymm5, 32(%rdx)
        vmovupd %ymm6, (%rsi)
        vmovupd %ymm7, 32(%rsi)

        addq    $8, %r14
        jmp     .Lmm_col\@
.Lmm_colend\@:
        /* next group of 4 rows                                    */
        movq    168(%rsp), %rax
        leaq    (%r13,%rax,4), %r13
        movq    144(%rsp), %rax
        leaq    (%r12,%rax,4), %r12
        decq    176(%rsp)
        jnz     .Lmm_block\@
.Lmm_skip\@:
        .endm

        /* -------------------------------------------------------------
         * SCALARPASS: scalar dot products for
         *   i = 184(%rsp) .. 200(%rsp)-1
         *   j = 192(%rsp) .. 208(%rsp)-1
         *   O[i][j] = sum_p L[i][p] * R[p][j]
         * Needs the slots set up by MMPROD.
         */
        .macro  SCALARPASS
.Lsp_i\@:
        movq    184(%rsp), %rax          /* i                        */
        cmpq    200(%rsp), %rax          /* i >= i_end ?             */
        jae     .Lsp_done\@

        imulq   168(%rsp), %rax          /* i * mrow                 */
        addq    120(%rsp), %rax          /* &L(i,0)                  */
        movq    %rax, 232(%rsp)
        movq    184(%rsp), %rax
        imulq   144(%rsp), %rax          /* i * stride               */
        addq    136(%rsp), %rax          /* &O(i,0)                  */
        movq    %rax, 224(%rsp)

.Lsp_j\@:
        movq    192(%rsp), %rcx          /* j                        */
        cmpq    208(%rsp), %rcx          /* j >= j_end ?             */
        jae     .Lsp_nextrow\@

        vxorpd  %xmm0, %xmm0, %xmm0      /* sum = 0                  */
        movq    232(%rsp), %rdx          /* &L(i,0)                  */
        movq    128(%rsp), %rsi
        leaq    (%rsi,%rcx,8), %rsi      /* &R(0,j)                  */
        xorq    %rbx, %rbx               /* p = 0                    */
.Lsp_p\@:
        cmpq    104(%rsp), %rbx          /* p >= m ?                 */
        jae     .Lsp_pe\@
        vmovsd  (%rdx), %xmm1
        vmovsd  (%rsi), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %rdx
        addq    144(%rsp), %rsi
        incq    %rbx
        jmp     .Lsp_p\@
.Lsp_pe\@:
        movq    224(%rsp), %rdx
        movq    192(%rsp), %rax
        vmovsd  %xmm0, (%rdx,%rax,8)     /* O(i,j) = sum             */
        incq    192(%rsp)
        jmp     .Lsp_j\@

.Lsp_nextrow\@:
        incq    184(%rsp)
        jmp     .Lsp_i\@
.Lsp_done\@:
        .endm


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
        subq    $256, %rsp

        movq    %rdi, 0(%rsp)            /* ni                       */
        movq    %rsi, 8(%rsp)            /* nj                       */
        movq    %rdx, 16(%rsp)           /* nk                       */
        movq    %rcx, 24(%rsp)           /* nl                       */
        movq    %r8,  32(%rsp)           /* nm                       */
        movq    %r9,  40(%rsp)           /* E                        */

        movq    312(%rsp), %rax
        movq    %rax, 48(%rsp)           /* A                        */
        movq    320(%rsp), %rax
        movq    %rax, 56(%rsp)           /* B                        */
        movq    328(%rsp), %rax
        movq    %rax, 64(%rsp)           /* F                        */
        movq    336(%rsp), %rax
        movq    %rax, 72(%rsp)           /* C                        */
        movq    344(%rsp), %rax
        movq    %rax, 80(%rsp)           /* D                        */
        movq    352(%rsp), %rax
        movq    %rax, 88(%rsp)           /* G                        */

        /* ==================== E = A * B ========================== */
        movq    0(%rsp), %r12            /* nr = ni                  */
        movq    8(%rsp), %r13            /* n  = nj                  */
        movq    16(%rsp), %r14           /* m  = nk                  */
        movq    48(%rsp), %rbx           /* L  = A                   */
        movq    56(%rsp), %rbp           /* R  = B                   */
        movq    40(%rsp), %r15           /* O  = E                   */
        MMPROD

        /* border: rows [0,nrow4) x cols [ncol8,n)                  */
        movq    $0, 184(%rsp)
        movq    160(%rsp), %rax
        movq    %rax, 200(%rsp)
        movq    152(%rsp), %rax
        movq    %rax, 192(%rsp)
        movq    112(%rsp), %rax
        movq    %rax, 208(%rsp)
        SCALARPASS

        /* border: rows [nrow4,nr) x cols [0,n)                    */
        movq    160(%rsp), %rax
        movq    %rax, 184(%rsp)
        movq    96(%rsp), %rax
        movq    %rax, 200(%rsp)
        movq    $0, 192(%rsp)
        movq    112(%rsp), %rax
        movq    %rax, 208(%rsp)
        SCALARPASS

        /* ==================== F = C * D ========================== */
        movq    8(%rsp), %r12            /* nr = nj                  */
        movq    24(%rsp), %r13           /* n  = nl                  */
        movq    32(%rsp), %r14           /* m  = nm                  */
        movq    72(%rsp), %rbx           /* L  = C                   */
        movq    80(%rsp), %rbp           /* R  = D                   */
        movq    64(%rsp), %r15           /* O  = F                   */
        MMPROD

        /* border: rows [0,nrow4) x cols [ncol8,n)                  */
        movq    $0, 184(%rsp)
        movq    160(%rsp), %rax
        movq    %rax, 200(%rsp)
        movq    152(%rsp), %rax
        movq    %rax, 192(%rsp)
        movq    112(%rsp), %rax
        movq    %rax, 208(%rsp)
        SCALARPASS

        /* border: rows [nrow4,nr) x cols [0,n)                    */
        movq    160(%rsp), %rax
        movq    %rax, 184(%rsp)
        movq    96(%rsp), %rax
        movq    %rax, 200(%rsp)
        movq    $0, 192(%rsp)
        movq    112(%rsp), %rax
        movq    %rax, 208(%rsp)
        SCALARPASS

        /* ==================== G = E * F ========================== */
        movq    0(%rsp), %r12            /* nr = ni                  */
        movq    24(%rsp), %r13           /* n  = nl                  */
        movq    8(%rsp),  %r14           /* m  = nj                  */
        movq    40(%rsp), %rbx           /* L  = E                   */
        movq    64(%rsp), %rbp           /* R  = F                   */
        movq    88(%rsp), %r15           /* O  = G                   */
        MMPROD

        /* border: rows [0,nrow4) x cols [ncol8,n)                  */
        movq    $0, 184(%rsp)
        movq    160(%rsp), %rax
        movq    %rax, 200(%rsp)
        movq    152(%rsp), %rax
        movq    %rax, 192(%rsp)
        movq    112(%rsp), %rax
        movq    %rax, 208(%rsp)
        SCALARPASS

        /* border: rows [nrow4,nr) x cols [0,n)                    */
        movq    160(%rsp), %rax
        movq    %rax, 184(%rsp)
        movq    96(%rsp), %rax
        movq    %rax, 200(%rsp)
        movq    $0, 192(%rsp)
        movq    112(%rsp), %rax
        movq    %rax, 208(%rsp)
        SCALARPASS

        addq    $256, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
