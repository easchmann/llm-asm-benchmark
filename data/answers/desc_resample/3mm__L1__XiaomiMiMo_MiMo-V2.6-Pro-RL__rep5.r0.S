/* ============================================================================
 * mm3(long ni, long nj, long nk, long nl, long nm,
 *     double *E, const double *A, const double *B,
 *     double *F, const double *C, const double *D, double *G)
 *
 *      A : ni x nk , B : nk x nj   ->  E : ni x nj   (scratch)
 *      C : nj x nm , D : nm x nl   ->  F : nj x nl   (scratch)
 *      E : ni x nj , F : nj x nl   ->  G : ni x nl   (output)
 *
 * All matrices are row-major: element (i,j) of a matrix with c columns is at
 * index i*c + j.  All sizes are run-time values and are at least 1.
 *
 * Each product  O (M x N) = L (M x K) * R (K x N)  is evaluated in tiles that
 * cover 4 rows of L/O and 4 columns of R/O using AVX (4 doubles per ymm).
 * Rows/columns left over are computed with a scalar fallback.
 * ========================================================================== */

        .text

/* ----------------------------------------------------------------------
 * DT :  compute one output element
 *          *rcx = sum_k  (rax)[k] * *(r11 + k*8N)
 *   rax = L + i*8K        row of the left matrix
 *   r11 = R + j*8         column of the right matrix
 *   rcx = O + i*8N + j*8  destination element
 *   r12 = K , r14 = 8*N
 *   clobbers rbp, xmm0, xmm1 ; r11 ends at (column start + K*8N)
 */
        .macro  DT
        vxorpd  %xmm0, %xmm0, %xmm0
        xorl    %ebp, %ebp
1:
        vmovsd  (%rax,%rbp,8), %xmm1
        vmulsd  (%r11), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    %r14, %r11
        incq    %rbp
        cmpq    %r12, %rbp
        jne     1b
        vmovsd  %xmm0, (%rcx)
        .endm

/* ----------------------------------------------------------------------
 * SREG : scalar pass over  r8 rows  x  48(%rsp) columns
 *   rbx = L row pointer  (advances by 8*K per row)
 *   rdi = O row pointer  (advances by 8*N per row)
 *   r9  = R column start of the region
 *   r10 = byte offset of the region inside an O row
 *   r12 = K , r13 = 8*K , r14 = 8*N
 */
        .macro  SREG
        testq   %r8, %r8
        je      25f
        movq    48(%rsp), %r15
        testq   %r15, %r15
        je      25f
24:                                     /* row loop */
        movq    %rbx, %rax
        movq    %r9, %rdx
        leaq    (%rdi,%r10), %rcx
        movq    48(%rsp), %r15
27:                                     /* column loop */
        movq    %rdx, %r11
        DT
        addq    $8, %rdx
        addq    $8, %rcx
        decq    %r15
        jnz     27b
        addq    %r13, %rbx
        addq    %r14, %rdi
        decq    %r8
        jnz     24b
25:
        .endm

/* ----------------------------------------------------------------------
 * MATMUL : O (M x N) = L (M x K) * R (K x N), row major, AVX
 *   rdi = M , rsi = K , rdx = N , rcx = L , r8 = R , r9 = O
 *   All registers are clobbered.  Uses 48..112(%rsp) as scratch.
 */
        .macro  MATMUL
        testq   %rsi, %rsi
        jle     7f                      /* K < 1 : nothing to do */

        movq    %rdi, %r15              /* M */
        movq    %rsi, %r12              /* K */
        leaq    (,%rsi,8), %r13         /* 8*K : row stride of L */
        leaq    (,%rdx,8), %r14         /* 8*N : row stride of R and O */
        movq    %rcx, 64(%rsp)          /* L base */
        movq    %r9, 72(%rsp)           /* O base */
        movq    %rdx, 112(%rsp)         /* N */
        movq    %r8, %rsi               /* R base */
        movq    %rdx, %rax
        andq    $3, %rax
        movq    %rax, 48(%rsp)          /* scalar column count = N & 3 */
        movq    %rdx, %rax
        shrq    $2, %rax
        movq    %rax, 56(%rsp)          /* number of 4 column blocks */
        movq    %r15, %rax
        andq    $3, %rax
        movq    %rax, 96(%rsp)          /* tail rows = M & 3 */
        movq    %r15, %rax
        andq    $-4, %rax
        movq    %rax, 104(%rsp)         /* full rows = M & ~3 */
        shrq    $2, %r15                /* number of 4 row groups */
        movq    %rcx, %rbx
        movq    %r9, %rdi

        /* ---- vectorized: 4 rows of L/O x 4 columns of R/O ---- */
        testq   %r15, %r15
        je      30f
20:                                     /* row group loop */
        movq    56(%rsp), %rax
        testq   %rax, %rax
        je      29f
        movq    %rax, 80(%rsp)          /* column block counter */
        movq    %rsi, %r8               /* R block pointer */
        movq    %rdi, %r9               /* O block pointer */
21:                                     /* column block loop */
        leaq    (%rbx,%r13), %rcx
        leaq    (%rbx,%r13,2), %rdx
        leaq    (%rdx,%r13), %r10
        movq    %r8, %r11
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        xorl    %ebp, %ebp
22:                                     /* k loop */
        vmovupd     (%r11), %ymm4
        vbroadcastsd (%rbx,%rbp,8), %ymm5
        vmulpd      %ymm4, %ymm5, %ymm5
        vaddpd      %ymm5, %ymm0, %ymm0
        vbroadcastsd (%rcx,%rbp,8), %ymm6
        vmulpd      %ymm4, %ymm6, %ymm6
        vaddpd      %ymm6, %ymm1, %ymm1
        vbroadcastsd (%rdx,%rbp,8), %ymm7
        vmulpd      %ymm4, %ymm7, %ymm7
        vaddpd      %ymm7, %ymm2, %ymm2
        vbroadcastsd (%r10,%rbp,8), %ymm8
        vmulpd      %ymm4, %ymm8, %ymm8
        vaddpd      %ymm8, %ymm3, %ymm3
        addq    %r14, %r11
        incq    %rbp
        cmpq    %r12, %rbp
        jne     22b
        vmovupd %ymm0, (%r9)
        vmovupd %ymm1, (%r9,%r14)
        vmovupd %ymm2, (%r9,%r14,2)
        leaq    (%r9,%r14,2), %r10
        vmovupd %ymm3, (%r10,%r14)
        addq    $32, %r8
        addq    $32, %r9
        decq    80(%rsp)
        jnz     21b
29:
        leaq    (%rbx,%r13,4), %rbx     /* next 4 rows of L */
        leaq    (%rdi,%r14,4), %rdi     /* next 4 rows of O */
        decq    %r15
        jnz     20b
30:

        /* ---- columns left over in the full rows ---- */
        movq    104(%rsp), %r8
        movq    64(%rsp), %rbx
        movq    72(%rsp), %rdi
        movq    56(%rsp), %r10
        shlq    $5, %r10                /* nblocks * 32 bytes */
        leaq    (%rsi,%r10), %r9
        SREG

        /* ---- rows left over (all columns) ---- */
        movq    112(%rsp), %rax
        movq    %rax, 48(%rsp)          /* scalar column count = N */
        movq    96(%rsp), %r8
        movq    104(%rsp), %rax
        movq    %rax, %rdx
        imulq   %r13, %rax
        addq    64(%rsp), %rax
        movq    %rax, %rbx
        imulq   %r14, %rdx
        addq    72(%rsp), %rdx
        movq    %rdx, %rdi
        movq    %rsi, %r9
        xorl    %r10d, %r10d
        SREG
7:
        .endm

/* ========================================================================== */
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

        /* incoming register arguments */
        movq    %rdi,  0(%rsp)          /* ni */
        movq    %rsi,  8(%rsp)          /* nj */
        movq    %rdx, 16(%rsp)          /* nk */
        movq    %rcx, 24(%rsp)          /* nl */
        movq    %r8,  32(%rsp)          /* nm */
        movq    %r9,  40(%rsp)          /* E  */
        /* incoming stack arguments:
         *   A = 184(%rsp), B = 192(%rsp), F = 200(%rsp),
         *   C = 208(%rsp), D = 216(%rsp), G = 224(%rsp)               */

        /* ---- E = A * B   : ni x nk  *  nk x nj ---- */
        movq    0(%rsp), %rdi           /* M = ni */
        movq    16(%rsp), %rsi          /* K = nk */
        movq    8(%rsp), %rdx           /* N = nj */
        movq    184(%rsp), %rcx         /* A */
        movq    192(%rsp), %r8          /* B */
        movq    40(%rsp), %r9           /* E */
        MATMUL

        /* ---- F = C * D   : nj x nm  *  nm x nl ---- */
        movq    8(%rsp), %rdi           /* M = nj */
        movq    32(%rsp), %rsi          /* K = nm */
        movq    24(%rsp), %rdx          /* N = nl */
        movq    208(%rsp), %rcx         /* C */
        movq    216(%rsp), %r8          /* D */
        movq    200(%rsp), %r9          /* F */
        MATMUL

        /* ---- G = E * F   : ni x nj  *  nj x nl ---- */
        movq    0(%rsp), %rdi           /* M = ni */
        movq    8(%rsp), %rsi           /* K = nj */
        movq    24(%rsp), %rdx          /* N = nl */
        movq    40(%rsp), %rcx          /* E */
        movq    200(%rsp), %r8          /* F */
        movq    224(%rsp), %r9          /* G */
        MATMUL

        addq    $128, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
