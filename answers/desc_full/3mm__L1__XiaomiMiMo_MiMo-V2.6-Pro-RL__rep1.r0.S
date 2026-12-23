/* ------------------------------------------------------------------
 * mm3(long ni, long nj, long nk, long nl, long nm,
 *     double *E, const double *A, const double *B,
 *     double *F, const double *C, const double *D,
 *     double *G)
 *
 *     E = A*B   (ni x nk) * (nk x nj) -> ni x nj
 *     F = C*D   (nj x nm) * (nm x nl) -> nj x nl
 *     G = E*F   (ni x nj) * (nj x nl) -> ni x nl
 *
 * All matrices are row-major.  GNU as, AT&T syntax, System V ABI.
 * AVX2 only (4 doubles / ymm).  No external calls, no AVX-512.
 * The inner products are accumulated in increasing k order without
 * FMA fusion, so the results match a plain scalar reference exactly.
 * ------------------------------------------------------------------ */

        .text

/* ------------------------------------------------------------------
 * MATMUL -- generic  out(i,j) = sum_k M1(i,k) * M2(k,j)
 *
 *   %rdi = rows (>= 1)          %rcx = M1  (lda = K)
 *   %rsi = cols (>= 1)          %r8  = M2  (ldb = cols)
 *   %rdx = K    (>= 1)          %r9  = out (ldc = cols)
 *
 * Clobbers %rax, %rbx, %rdi, %rsi, %rdx, %rcx, %r9,
 *          %r10-%r14 and ymm0-ymm5, xmm6, xmm7
 * (%r8 = M2 base is kept untouched, %r15 is not used).
 * ------------------------------------------------------------------ */
        .macro  MATMUL
        .p2align 4

        mov     %rsi, %r13
        shl     $3, %r13                /* r13 = cols*8   (row stride bytes) */
        mov     %rdx, %r14
        shl     $3, %r14                /* r14 = K*8      (M1 row stride)    */

.Lrow\@:
        xor     %r10, %r10              /* byte offset of current column block */

/* ---------- 16 columns at a time (4 ymm accumulators) ---------- */
.Lb16\@:
        mov     %r13, %rax
        sub     %r10, %rax              /* bytes left in this output row */
        cmp     $128, %rax
        jb      .Lb4\@

        lea     (%r8,%r10,1), %rbx      /* cursor into M2   */
        mov     %rcx, %r12              /* cursor into M1   */
        mov     %rdx, %r11              /* k counter = K    */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

.Lk16\@:
        vbroadcastsd (%r12), %ymm4      /* a = M1[i][k]                     */
        vmovupd (%rbx), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmovupd 32(%rbx), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        vmovupd 64(%rbx), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        vmovupd 96(%rbx), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3
        add     $8, %r12                /* next k of M1     */
        add     %r13, %rbx              /* next k of M2     */
        dec     %r11
        jnz     .Lk16\@

        vmovupd %ymm0, (%r9,%r10,1)
        vmovupd %ymm1, 32(%r9,%r10,1)
        vmovupd %ymm2, 64(%r9,%r10,1)
        vmovupd %ymm3, 96(%r9,%r10,1)
        add     $128, %r10
        jmp     .Lb16\@

/* ---------- 4 columns at a time (1 ymm accumulator) ---------- */
.Lb4\@:
        mov     %r13, %rax
        sub     %r10, %rax
        cmp     $32, %rax
        jb      .Lsc\@

        lea     (%r8,%r10,1), %rbx
        mov     %rcx, %r12
        mov     %rdx, %r11
        vxorpd  %ymm0, %ymm0, %ymm0

.Lk4\@:
        vbroadcastsd (%r12), %ymm4
        vmovupd (%rbx), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        add     $8, %r12
        add     %r13, %rbx
        dec     %r11
        jnz     .Lk4\@

        vmovupd %ymm0, (%r9,%r10,1)
        add     $32, %r10
        jmp     .Lb4\@

/* ---------- last 1..3 columns, scalar ---------- */
        /* %rax still holds the number of bytes left (< 32) here */
.Lsc\@:
        test    %rax, %rax
        jz      .Lnrow\@

.Lscol\@:
        lea     (%r8,%r10,1), %rbx      /* &M2[0][j] */
        mov     %rcx, %r12              /* &M1[i][0] */
        mov     %rdx, %r11              /* k counter */
        vxorpd  %xmm6, %xmm6, %xmm6
.Lsk\@:
        vmovsd  (%r12), %xmm7
        vmulsd  (%rbx), %xmm7, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        add     $8, %r12
        add     %r13, %rbx
        dec     %r11
        jnz     .Lsk\@
        vmovsd  %xmm6, (%r9,%r10,1)
        add     $8, %r10
        sub     $8, %rax
        jnz     .Lscol\@

/* ---------- next row ---------- */
.Lnrow\@:
        add     %r14, %rcx              /* next row of M1 */
        add     %r13, %r9               /* next row of out */
        dec     %rdi
        jnz     .Lrow\@
        .endm



        .globl  mm3
        .type   mm3, @function
        .p2align 4
mm3:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $56, %rsp               /* locals; keeps %rsp 16-byte aligned */

        /*
         * local slots (below %rbp):
         *   -48(%rbp) ni     -56(%rbp) nj     -64(%rbp) nk
         *   -72(%rbp) nl     -80(%rbp) nm     -88(%rbp) E
         */
        mov     %rdi, -48(%rbp)         /* ni */
        mov     %rsi, -56(%rbp)         /* nj */
        mov     %rdx, -64(%rbp)         /* nk */
        mov     %rcx, -72(%rbp)         /* nl */
        mov     %r8, -80(%rbp)          /* nm */
        mov     %r9, -88(%rbp)          /* E  */

        /* ======== E = A * B :  (ni x nk) * (nk x nj) -> ni x nj ======== */
        mov     -48(%rbp), %rdi         /* rows = ni   */
        mov     -56(%rbp), %rsi         /* cols = nj   */
        mov     -64(%rbp), %rdx         /* K    = nk   */
        mov     16(%rbp), %rcx          /* M1   = A    */
        mov     24(%rbp), %r8           /* M2   = B    */
        mov     -88(%rbp), %r9          /* out  = E    */
        MATMUL

        /* ======== F = C * D :  (nj x nm) * (nm x nl) -> nj x nl ======== */
        mov     -56(%rbp), %rdi         /* rows = nj   */
        mov     -72(%rbp), %rsi         /* cols = nl   */
        mov     -80(%rbp), %rdx         /* K    = nm   */
        mov     40(%rbp), %rcx          /* M1   = C    */
        mov     48(%rbp), %r8           /* M2   = D    */
        mov     32(%rbp), %r9           /* out  = F    */
        MATMUL

        /* ======== G = E * F :  (ni x nj) * (nj x nl) -> ni x nl ======== */
        mov     -48(%rbp), %rdi         /* rows = ni   */
        mov     -72(%rbp), %rsi         /* cols = nl   */
        mov     -56(%rbp), %rdx         /* K    = nj   */
        mov     -88(%rbp), %rcx         /* M1   = E    */
        mov     32(%rbp), %r8           /* M2   = F    */
        mov     56(%rbp), %r9           /* out  = G    */
        MATMUL

        vzeroupper
        add     $56, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret
        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
