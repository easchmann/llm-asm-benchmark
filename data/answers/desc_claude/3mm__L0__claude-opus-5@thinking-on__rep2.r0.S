/* 3mm: E = A*B ; F = C*D ; G = E*F
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 * Each product is computed with a cache-blocked (j,k) "axpy" kernel
 * (i -> k -> j order), 8 doubles wide with AVX, k unrolled by 2.
 * No FMA / AVX-512 used.  Accumulation order per output element is
 * strictly increasing k, so results match the scalar reference exactly.
 */

        .text

        /* blocking factors (Y panel = KBSZ x JBSZ doubles = 256 KiB) */
        .set JBSZ,  128
        .set KBSZ,  256

        /* ---- per-GEMM scratch slots (rsp relative) ---- */
        .set S_M,    0
        .set S_N,    8
        .set S_K,    16
        .set S_X,    24
        .set S_Y,    32
        .set S_R,    40
        .set S_N8,   48
        .set S_K8,   56
        .set S_JJ,   64
        .set S_JB,   72
        .set S_KK0,  80
        .set S_KEND, 88
        .set S_JBM7, 96
        .set S_JBM3, 104
        /* ---- saved parameters ---- */
        .set P_NI,   112
        .set P_NJ,   120
        .set P_NK,   128
        .set P_NL,   136
        .set P_NM,   144
        .set P_E,    152
        .set P_A,    160
        .set P_B,    168
        .set P_F,    176
        .set P_C,    184
        .set P_D,    192
        .set P_G,    200
        .set FRAME,  232
        /* incoming stack arguments, after 6 pushes + sub $FRAME */
        .set A_A,    FRAME+48+8
        .set A_B,    FRAME+48+16
        .set A_F,    FRAME+48+24
        .set A_C,    FRAME+48+32
        .set A_D,    FRAME+48+40
        .set A_G,    FRAME+48+48

/* ---------------------------------------------------------------- *
 *  GEMM macro:  R(m x n) = X(m x kk) * Y(kk x n)      (row-major)
 *  in: %rdi=m  %rsi=n  %rdx=kk  %rcx=X  %r8=Y  %r9=R
 *  clobbers everything except %rsp and the frame slots P_*
 * ---------------------------------------------------------------- */
.macro GEMM id
        mov     %rdi, S_M(%rsp)
        mov     %rsi, S_N(%rsp)
        mov     %rdx, S_K(%rsp)
        mov     %rcx, S_X(%rsp)
        mov     %r8,  S_Y(%rsp)
        mov     %r9,  S_R(%rsp)

        mov     %rsi, %rax
        shl     $3, %rax
        mov     %rax, S_N8(%rsp)          /* n*8  */
        mov     %rdx, %rax
        shl     $3, %rax
        mov     %rax, S_K8(%rsp)          /* kk*8 */

        /* ---- R[0 .. m*n) = 0 ---- */
        mov     %rdi, %rax
        imul    %rsi, %rax                /* total = m*n */
        mov     %r9, %rcx
        vxorpd  %xmm0, %xmm0, %xmm0
        xor     %r10, %r10
.Lzv\id:
        lea     4(%r10), %r11
        cmp     %rax, %r11
        jg      .Lzs\id
        vmovupd %ymm0, (%rcx,%r10,8)
        mov     %r11, %r10
        jmp     .Lzv\id
.Lzs\id:
        cmp     %rax, %r10
        jge     .Lzd\id
        vmovsd  %xmm0, (%rcx,%r10,8)
        inc     %r10
        jmp     .Lzs\id
.Lzd\id:

        /* ---- loop over column blocks of R / Y ---- */
        movq    $0, S_JJ(%rsp)
.Ljjloop\id:
        mov     S_JJ(%rsp), %rax
        cmp     S_N(%rsp), %rax
        jge     .Lgend\id
        mov     S_N(%rsp), %rcx
        sub     %rax, %rcx                /* n - jj */
        cmp     $JBSZ, %rcx
        jle     1f
        mov     $JBSZ, %rcx
1:
        mov     %rcx, S_JB(%rsp)          /* jb */
        lea     -7(%rcx), %rdx
        mov     %rdx, S_JBM7(%rsp)
        lea     -3(%rcx), %rdx
        mov     %rdx, S_JBM3(%rsp)

        /* ---- loop over k blocks ---- */
        movq    $0, S_KK0(%rsp)
.Lkkloop\id:
        mov     S_KK0(%rsp), %rbx
        cmp     S_K(%rsp), %rbx
        jge     .Ljjnext\id
        lea     KBSZ(%rbx), %rcx
        cmp     S_K(%rsp), %rcx
        jle     2f
        mov     S_K(%rsp), %rcx
2:
        mov     %rcx, S_KEND(%rsp)

        mov     S_N8(%rsp), %r12          /* n*8 */
        mov     S_JJ(%rsp), %rax
        mov     S_R(%rsp), %r13
        lea     (%r13,%rax,8), %r13       /* R + jj          (row 0)  */
        mov     %rbx, %rdx
        imul    %r12, %rdx
        add     S_Y(%rsp), %rdx
        lea     (%rdx,%rax,8), %rbp       /* Y + kk0*n + jj           */
        mov     S_X(%rsp), %r14
        lea     (%r14,%rbx,8), %r14       /* X + kk0         (row 0)  */

        xor     %r10, %r10                /* i = 0 */
.Liloop\id:
        cmp     S_M(%rsp), %r10
        jge     .Lkknext\id

        mov     %rbp, %r15                /* Y row k     */
        lea     (%rbp,%r12,1), %rcx       /* Y row k+1   */
        mov     %r14, %r8                 /* &X[i*kk+k]  */
        mov     %rbx, %r11                /* k = kk0     */

        /* ---- k unrolled by 2 ---- */
.Lk2\id:
        lea     2(%r11), %r9
        cmp     S_KEND(%rsp), %r9
        jg      .Lk1\id
        vbroadcastsd (%r8), %ymm14
        vbroadcastsd 8(%r8), %ymm15
        xor     %rax, %rax
.Lk2j8\id:
        cmp     S_JBM7(%rsp), %rax
        jge     .Lk2j4\id
        vmovupd (%r13,%rax,8), %ymm4
        vmovupd 32(%r13,%rax,8), %ymm5
        vmovupd (%r15,%rax,8), %ymm0
        vmovupd 32(%r15,%rax,8), %ymm1
        vmovupd (%rcx,%rax,8), %ymm2
        vmovupd 32(%rcx,%rax,8), %ymm3
        vmulpd  %ymm14, %ymm0, %ymm0
        vmulpd  %ymm14, %ymm1, %ymm1
        vmulpd  %ymm15, %ymm2, %ymm2
        vmulpd  %ymm15, %ymm3, %ymm3
        vaddpd  %ymm0, %ymm4, %ymm4
        vaddpd  %ymm1, %ymm5, %ymm5
        vaddpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm3, %ymm5, %ymm5
        vmovupd %ymm4, (%r13,%rax,8)
        vmovupd %ymm5, 32(%r13,%rax,8)
        add     $8, %rax
        jmp     .Lk2j8\id
.Lk2j4\id:
        cmp     S_JBM3(%rsp), %rax
        jge     .Lk2j1\id
        vmovupd (%r13,%rax,8), %ymm4
        vmovupd (%r15,%rax,8), %ymm0
        vmovupd (%rcx,%rax,8), %ymm2
        vmulpd  %ymm14, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm2, %ymm2
        vaddpd  %ymm0, %ymm4, %ymm4
        vaddpd  %ymm2, %ymm4, %ymm4
        vmovupd %ymm4, (%r13,%rax,8)
        add     $4, %rax
        jmp     .Lk2j4\id
.Lk2j1\id:
        cmp     S_JB(%rsp), %rax
        jge     .Lk2jd\id
        vmovsd  (%r13,%rax,8), %xmm4
        vmovsd  (%r15,%rax,8), %xmm0
        vmovsd  (%rcx,%rax,8), %xmm2
        vmulsd  %xmm14, %xmm0, %xmm0
        vmulsd  %xmm15, %xmm2, %xmm2
        vaddsd  %xmm0, %xmm4, %xmm4
        vaddsd  %xmm2, %xmm4, %xmm4
        vmovsd  %xmm4, (%r13,%rax,8)
        inc     %rax
        jmp     .Lk2j1\id
.Lk2jd\id:
        lea     (%r15,%r12,2), %r15
        lea     (%rcx,%r12,2), %rcx
        add     $16, %r8
        add     $2, %r11
        jmp     .Lk2\id

        /* ---- remaining k (at most one) ---- */
.Lk1\id:
        cmp     S_KEND(%rsp), %r11
        jge     .Lkdone\id
        vbroadcastsd (%r8), %ymm14
        xor     %rax, %rax
.Lk1j8\id:
        cmp     S_JBM7(%rsp), %rax
        jge     .Lk1j4\id
        vmovupd (%r13,%rax,8), %ymm4
        vmovupd 32(%r13,%rax,8), %ymm5
        vmovupd (%r15,%rax,8), %ymm0
        vmovupd 32(%r15,%rax,8), %ymm1
        vmulpd  %ymm14, %ymm0, %ymm0
        vmulpd  %ymm14, %ymm1, %ymm1
        vaddpd  %ymm0, %ymm4, %ymm4
        vaddpd  %ymm1, %ymm5, %ymm5
        vmovupd %ymm4, (%r13,%rax,8)
        vmovupd %ymm5, 32(%r13,%rax,8)
        add     $8, %rax
        jmp     .Lk1j8\id
.Lk1j4\id:
        cmp     S_JBM3(%rsp), %rax
        jge     .Lk1j1\id
        vmovupd (%r13,%rax,8), %ymm4
        vmovupd (%r15,%rax,8), %ymm0
        vmulpd  %ymm14, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm4, %ymm4
        vmovupd %ymm4, (%r13,%rax,8)
        add     $4, %rax
        jmp     .Lk1j4\id
.Lk1j1\id:
        cmp     S_JB(%rsp), %rax
        jge     .Lk1jd\id
        vmovsd  (%r13,%rax,8), %xmm4
        vmovsd  (%r15,%rax,8), %xmm0
        vmulsd  %xmm14, %xmm0, %xmm0
        vaddsd  %xmm0, %xmm4, %xmm4
        vmovsd  %xmm4, (%r13,%rax,8)
        inc     %rax
        jmp     .Lk1j1\id
.Lk1jd\id:
        add     %r12, %r15
        add     %r12, %rcx
        add     $8, %r8
        inc     %r11
        jmp     .Lk1\id

.Lkdone\id:
        add     S_N8(%rsp), %r13          /* next R row */
        add     S_K8(%rsp), %r14          /* next X row */
        inc     %r10
        jmp     .Liloop\id

.Lkknext\id:
        mov     S_KK0(%rsp), %rax
        add     $KBSZ, %rax
        mov     %rax, S_KK0(%rsp)
        jmp     .Lkkloop\id

.Ljjnext\id:
        mov     S_JJ(%rsp), %rax
        add     $JBSZ, %rax
        mov     %rax, S_JJ(%rsp)
        jmp     .Ljjloop\id

.Lgend\id:
.endm

/* ---------------------------------------------------------------- */

        .globl  mm3
        .type   mm3, @function
        .align  16
mm3:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $FRAME, %rsp

        mov     %rdi, P_NI(%rsp)
        mov     %rsi, P_NJ(%rsp)
        mov     %rdx, P_NK(%rsp)
        mov     %rcx, P_NL(%rsp)
        mov     %r8,  P_NM(%rsp)
        mov     %r9,  P_E(%rsp)
        mov     A_A(%rsp), %rax
        mov     %rax, P_A(%rsp)
        mov     A_B(%rsp), %rax
        mov     %rax, P_B(%rsp)
        mov     A_F(%rsp), %rax
        mov     %rax, P_F(%rsp)
        mov     A_C(%rsp), %rax
        mov     %rax, P_C(%rsp)
        mov     A_D(%rsp), %rax
        mov     %rax, P_D(%rsp)
        mov     A_G(%rsp), %rax
        mov     %rax, P_G(%rsp)

        /* E(ni x nj) = A(ni x nk) * B(nk x nj) */
        mov     P_NI(%rsp), %rdi
        mov     P_NJ(%rsp), %rsi
        mov     P_NK(%rsp), %rdx
        mov     P_A(%rsp),  %rcx
        mov     P_B(%rsp),  %r8
        mov     P_E(%rsp),  %r9
        GEMM    1

        /* F(nj x nl) = C(nj x nm) * D(nm x nl) */
        mov     P_NJ(%rsp), %rdi
        mov     P_NL(%rsp), %rsi
        mov     P_NM(%rsp), %rdx
        mov     P_C(%rsp),  %rcx
        mov     P_D(%rsp),  %r8
        mov     P_F(%rsp),  %r9
        GEMM    2

        /* G(ni x nl) = E(ni x nj) * F(nj x nl) */
        mov     P_NI(%rsp), %rdi
        mov     P_NL(%rsp), %rsi
        mov     P_NJ(%rsp), %rdx
        mov     P_E(%rsp),  %rcx
        mov     P_F(%rsp),  %r8
        mov     P_G(%rsp),  %r9
        GEMM    3

        vzeroupper
        add     $FRAME, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
