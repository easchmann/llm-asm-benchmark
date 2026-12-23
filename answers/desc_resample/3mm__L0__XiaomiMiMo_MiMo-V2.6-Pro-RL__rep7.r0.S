/* ----------------------------------------------------------------
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D,
 *          double *G)
 *
 *   E = A * B     (ni x nk  *  nk x nj)
 *   F = C * D     (nj x nm  *  nm x nl)
 *   G = E * F     (ni x nj  *  nj x nl)
 *   All matrices row-major.
 *
 * Strategy: for every output element the dot product over the shared
 * index is accumulated from 0.0 in increasing order - exactly the same
 * order (and the same rounding, i.e. no fused multiply-add) as the C
 * reference.  The column index of the output is walked in 4-wide AVX
 * blocks; a scalar loop covers the remaining 1..3 columns.
 * ---------------------------------------------------------------- */

        .text
        .globl  mm3
        .type   mm3, @function
        .p2align 4
mm3:
        pushq   %rdi                    /* saved: ni    (sp+88) */
        pushq   %rsi                    /* saved: nj    (sp+80) */
        pushq   %rdx                    /* saved: nk    (sp+72) */
        pushq   %rcx                    /* saved: nl    (sp+64) */
        pushq   %r8                     /* saved: nm    (sp+56) */
        pushq   %r9                     /* saved: E     (sp+48) */
        pushq   %rbx                    /* saved: rbx   (sp+40) */
        pushq   %rbp                    /* saved: rbp   (sp+32) */
        pushq   %r12                    /* saved: r12   (sp+24) */
        pushq   %r13                    /* saved: r13   (sp+16) */
        pushq   %r14                    /* saved: r14   (sp+8 ) */
        pushq   %r15                    /* saved: r15   (sp+0 ) */

        /* Stack layout from here on:
         *    0: r15      8: r14    16: r13   24: r12   32: rbp   40: rbx
         *   48: E       56: nm     64: nl    72: nk    80: nj    88: ni
         *   96: return address
         *  104: A      112: B    120: F   128: C    136: D    144: G
         */

/* ============================================================== *
 *  E = A * B
 *  E is ni x nj ,  A is ni x nk ,  B is nk x nj
 * ============================================================== */
        movq    104(%rsp), %rbx         /* rbx = A row base            */
        movq    48(%rsp),  %rbp         /* rbp = E row base            */
        movq    112(%rsp), %r9          /* r9  = B base                */
        movq    80(%rsp),  %r13         /* r13 = nj  (output columns)  */
        movq    %r13, %r12
        shlq    $3, %r12                /* r12 = nj*8 (row step of B,E)*/
        movq    72(%rsp),  %r15         /* r15 = nk  (depth)           */
        movq    %r15, %r14
        shlq    $3, %r14                /* r14 = nk*8 (row step of A)  */
        movq    88(%rsp),  %rdi         /* rdi = ni (row counter)      */

.L1i:   xorl    %esi, %esi              /* j = 0                       */
.L1j:   cmpq    %r13, %rsi
        jge     .L1next                 /* j >= nj                     */
        movq    %r13, %rax
        subq    %rsi, %rax              /* remaining = nj - j          */
        cmpq    $4, %rax
        jl      .L1tail                 /* less than 4 columns left    */

        leaq    (%r9,%rsi,8), %r10      /* r10 = &B[0][j]              */
        movq    %rbx, %r11              /* r11 = &A[i][0]              */
        movq    %r15, %rcx              /* rcx = nk                    */
        vxorpd  %ymm0, %ymm0, %ymm0     /* acc = 0.0                   */
.L1k:   vbroadcastsd (%r11), %ymm1      /* a = A[i][k]                 */
        vmulpd  (%r10), %ymm1, %ymm1    /* a * B[k][j..j+3]            */
        vaddpd  %ymm1, %ymm0, %ymm0     /* acc += ...                  */
        addq    $8, %r11
        addq    %r12, %r10              /* B row step = nj*8           */
        decq    %rcx
        jne     .L1k
        vmovupd %ymm0, (%rbp,%rsi,8)    /* E[i][j..j+3] = acc          */
        addq    $4, %rsi
        jmp     .L1j

.L1tail:                                /* scalar columns j .. nj-1    */
        leaq    (%r9,%rsi,8), %r10      /* r10 = &B[0][j]              */
        movq    %rbx, %r11              /* r11 = &A[i][0]              */
        movq    %r15, %rcx              /* rcx = nk                    */
        vxorpd  %ymm0, %ymm0, %ymm0
.L1tk:  vmovsd  (%r11), %xmm1           /* a = A[i][k]                 */
        vmulsd  (%r10), %xmm1, %xmm1    /* a * B[k][j]                 */
        vaddsd  %xmm1, %xmm0, %xmm0     /* acc += ...                  */
        addq    $8, %r11
        addq    %r12, %r10
        decq    %rcx
        jne     .L1tk
        vmovsd  %xmm0, (%rbp,%rsi,8)    /* E[i][j] = acc               */
        incq    %rsi
        jmp     .L1j

.L1next:
        addq    %r14, %rbx              /* next A row                  */
        addq    %r12, %rbp              /* next E row                  */
        decq    %rdi
        jne     .L1i

/* ============================================================== *
 *  F = C * D
 *  F is nj x nl ,  C is nj x nm ,  D is nm x nl
 * ============================================================== */
        movq    128(%rsp), %rbx         /* rbx = C row base            */
        movq    120(%rsp), %rbp         /* rbp = F row base            */
        movq    136(%rsp), %r9          /* r9  = D base                */
        movq    64(%rsp),  %r13         /* r13 = nl  (output columns)  */
        movq    %r13, %r12
        shlq    $3, %r12                /* r12 = nl*8 (row step of D,F)*/
        movq    56(%rsp),  %r15         /* r15 = nm  (depth)           */
        movq    %r15, %r14
        shlq    $3, %r14                /* r14 = nm*8 (row step of C)  */
        movq    80(%rsp),  %rdi         /* rdi = nj (row counter)      */

.L2i:   xorl    %esi, %esi              /* j = 0                       */
.L2j:   cmpq    %r13, %rsi
        jge     .L2next                 /* j >= nl                     */
        movq    %r13, %rax
        subq    %rsi, %rax              /* remaining = nl - j          */
        cmpq    $4, %rax
        jl      .L2tail                 /* less than 4 columns left    */

        leaq    (%r9,%rsi,8), %r10      /* r10 = &D[0][j]              */
        movq    %rbx, %r11              /* r11 = &C[i][0]              */
        movq    %r15, %rcx              /* rcx = nm                    */
        vxorpd  %ymm0, %ymm0, %ymm0     /* acc = 0.0                   */
.L2k:   vbroadcastsd (%r11), %ymm1      /* a = C[i][k]                 */
        vmulpd  (%r10), %ymm1, %ymm1    /* a * D[k][j..j+3]            */
        vaddpd  %ymm1, %ymm0, %ymm0     /* acc += ...                  */
        addq    $8, %r11
        addq    %r12, %r10              /* D row step = nl*8           */
        decq    %rcx
        jne     .L2k
        vmovupd %ymm0, (%rbp,%rsi,8)    /* F[i][j..j+3] = acc          */
        addq    $4, %rsi
        jmp     .L2j

.L2tail:                                /* scalar columns j .. nl-1    */
        leaq    (%r9,%rsi,8), %r10
        movq    %rbx, %r11
        movq    %r15, %rcx
        vxorpd  %ymm0, %ymm0, %ymm0
.L2tk:  vmovsd  (%r11), %xmm1
        vmulsd  (%r10), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %r11
        addq    %r12, %r10
        decq    %rcx
        jne     .L2tk
        vmovsd  %xmm0, (%rbp,%rsi,8)    /* F[i][j] = acc               */
        incq    %rsi
        jmp     .L2j

.L2next:
        addq    %r14, %rbx              /* next C row                  */
        addq    %r12, %rbp              /* next F row                  */
        decq    %rdi
        jne     .L2i

/* ============================================================== *
 *  G = E * F
 *  G is ni x nl ,  E is ni x nj ,  F is nj x nl
 * ============================================================== */
        movq    48(%rsp),  %rbx         /* rbx = E row base            */
        movq    144(%rsp), %rbp         /* rbp = G row base            */
        movq    120(%rsp), %r9          /* r9  = F base                */
        movq    64(%rsp),  %r13         /* r13 = nl  (output columns)  */
        movq    %r13, %r12
        shlq    $3, %r12                /* r12 = nl*8 (row step of F,G)*/
        movq    80(%rsp),  %r15         /* r15 = nj  (depth)           */
        movq    %r15, %r14
        shlq    $3, %r14                /* r14 = nj*8 (row step of E)  */
        movq    88(%rsp),  %rdi         /* rdi = ni (row counter)      */

.L3i:   xorl    %esi, %esi              /* j = 0                       */
.L3j:   cmpq    %r13, %rsi
        jge     .L3next                 /* j >= nl                     */
        movq    %r13, %rax
        subq    %rsi, %rax              /* remaining = nl - j          */
        cmpq    $4, %rax
        jl      .L3tail                 /* less than 4 columns left    */

        leaq    (%r9,%rsi,8), %r10      /* r10 = &F[0][j]              */
        movq    %rbx, %r11              /* r11 = &E[i][0]              */
        movq    %r15, %rcx              /* rcx = nj                    */
        vxorpd  %ymm0, %ymm0, %ymm0     /* acc = 0.0                   */
.L3k:   vbroadcastsd (%r11), %ymm1      /* a = E[i][k]                 */
        vmulpd  (%r10), %ymm1, %ymm1    /* a * F[k][j..j+3]            */
        vaddpd  %ymm1, %ymm0, %ymm0     /* acc += ...                  */
        addq    $8, %r11
        addq    %r12, %r10              /* F row step = nl*8           */
        decq    %rcx
        jne     .L3k
        vmovupd %ymm0, (%rbp,%rsi,8)    /* G[i][j..j+3] = acc          */
        addq    $4, %rsi
        jmp     .L3j

.L3tail:                                /* scalar columns j .. nl-1    */
        leaq    (%r9,%rsi,8), %r10
        movq    %rbx, %r11
        movq    %r15, %rcx
        vxorpd  %ymm0, %ymm0, %ymm0
.L3tk:  vmovsd  (%r11), %xmm1
        vmulsd  (%r10), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %r11
        addq    %r12, %r10
        decq    %rcx
        jne     .L3tk
        vmovsd  %xmm0, (%rbp,%rsi,8)    /* G[i][j] = acc               */
        incq    %rsi
        jmp     .L3j

.L3next:
        addq    %r14, %rbx              /* next E row                  */
        addq    %r12, %rbp              /* next G row                  */
        decq    %rdi
        jne     .L3i

/* ============================================================== */
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        addq    $48, %rsp                /* drop saved ni..nm, E       */
        ret
        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
