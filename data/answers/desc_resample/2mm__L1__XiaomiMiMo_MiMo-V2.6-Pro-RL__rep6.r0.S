/* mm2.S
 *
 *   tmp(i,j) = alpha * sum_k A(i,k) * B(k,j)          0 <= i < ni, 0 <= j < nj
 *   D(i,j)   = beta  * D(i,j)
 *              + sum_k tmp(i,k) * C(k,j)              0 <= i < ni, 0 <= j < nl
 *
 * Row-major layout:
 *   A : ni x nk ,  B : nk x nj ,  C : nj x nl ,  D : ni x nl ,  tmp : ni x nj
 *
 * System V AMD64 ABI arguments
 *   rdi = ni , rsi = nj , rdx = nk , rcx = nl
 *   xmm0 = alpha , xmm1 = beta
 *   r8 = tmp , r9 = A
 *   16(%rbp) = B , 24(%rbp) = C , 32(%rbp) = D      (stack arguments)
 *
 * Strategy: "ikj" loop order so that the inner-most loops walk both arrays
 * contiguously.  Inner loops are vectorised with AVX (4 doubles / step),
 * scalar clean-up for the remainder.  No function is called.
 */

/* ======================= row helper macros ========================== */

/* ZERO_ROW dst, cnt :  dst[0..cnt) <- 0.0
   clobbers: %ymm0, %rax, %r10, %r11 */
        .macro  ZERO_ROW dst, cnt
        movq    \cnt, %r10
        movq    %r10, %r11
        andq    $-4, %r10
        xorq    %rax, %rax
        jmp     3f
2:      vmovupd %ymm0, (\dst, %rax, 8)
        addq    $4, %rax
3:      cmpq    %r10, %rax
        jb      2b
4:      cmpq    %r11, %rax
        jae     5f
        vmovsd  %xmm0, (\dst, %rax, 8)
        addq    $1, %rax
        jmp     4b
5:
        .endm

/* AXPY_ROW dst, src, scl, cnt :  dst <- dst + scl * src
   \scl must be an %xmm holding a double.
   clobbers: %rax, %r10, %r11, %ymm4, %ymm5, %ymm6        */
        .macro  AXPY_ROW dst, src, scl, cnt
        movq    \cnt, %r10
        movq    %r10, %r11
        andq    $-4, %r10
        vbroadcastsd \scl, %ymm4
        xorq    %rax, %rax
        jmp     3f
2:      vmovupd (\src, %rax, 8), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vmovupd (\dst, %rax, 8), %ymm6
        vaddpd  %ymm5, %ymm6, %ymm6
        vmovupd %ymm6, (\dst, %rax, 8)
        addq    $4, %rax
3:      cmpq    %r10, %rax
        jb      2b
4:      cmpq    %r11, %rax
        jae     5f
        vmulsd  (\src, %rax, 8), \scl, %xmm5
        vaddsd  (\dst, %rax, 8), %xmm5, %xmm5
        vmovsd  %xmm5, (\dst, %rax, 8)
        addq    $1, %rax
        jmp     4b
5:
        .endm

/* SCALE_ROW dst, scl, cnt :  dst <- dst * scl
   \scl must be an %xmm holding a double.
   clobbers: %rax, %r10, %r11, %ymm4, %ymm5                 */
        .macro  SCALE_ROW dst, scl, cnt
        movq    \cnt, %r10
        movq    %r10, %r11
        andq    $-4, %r10
        vbroadcastsd \scl, %ymm4
        xorq    %rax, %rax
        jmp     3f
2:      vmovupd (\dst, %rax, 8), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vmovupd %ymm5, (\dst, %rax, 8)
        addq    $4, %rax
3:      cmpq    %r10, %rax
        jb      2b
4:      cmpq    %r11, %rax
        jae     5f
        vmulsd  (\dst, %rax, 8), \scl, %xmm5
        vmovsd  %xmm5, (\dst, %rax, 8)
        addq    $1, %rax
        jmp     4b
5:
        .endm

/* ============================= entry ================================ */

        .text
        .p2align 4
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $128, %rsp              /* rbp-160, 16-byte aligned */

        /* ----- spill all the arguments ----- */
        movq    %rdi,   -48(%rbp)       /* ni    */
        movq    %rsi,   -56(%rbp)       /* nj    */
        movq    %rdx,   -64(%rbp)       /* nk    */
        movq    %rcx,   -72(%rbp)       /* nl    */
        movsd   %xmm0,  -80(%rbp)       /* alpha */
        movsd   %xmm1,  -88(%rbp)       /* beta  */
        movq    %r8,    -96(%rbp)       /* tmp   */
        movq    %r9,   -104(%rbp)       /* A     */
        movq    16(%rbp), %rax
        movq    %rax,  -112(%rbp)       /* B     */
        movq    24(%rbp), %rax
        movq    %rax,  -120(%rbp)       /* C     */
        movq    32(%rbp), %rax
        movq    %rax,  -128(%rbp)       /* D     */

        /* keep alpha / beta in XMMs (nothing in this function calls out) */
        vmovsd  -80(%rbp), %xmm7        /* xmm7 = alpha */
        vmovsd  -88(%rbp), %xmm8        /* xmm8 = beta  */

        /* zero vector used by ZERO_ROW */
        vpxor   %ymm0, %ymm0, %ymm0

/* =================================================================== */
/*  PART 1 :  tmp = alpha * (A * B)                                     */
/* =================================================================== */

        xorq    %r12, %r12              /* i = 0 */
.Lp1_row:
        cmpq    -48(%rbp), %r12         /* i < ni ? */
        jge     .Lp2

        /* r13 = &tmp[i][0] */
        movq    -56(%rbp), %rax         /* nj */
        imulq   %r12, %rax              /* i * nj */
        movq    -96(%rbp), %r13
        leaq    (%r13,%rax,8), %r13

        /* r14 = &A[i][0] */
        movq    -64(%rbp), %rax         /* nk */
        imulq   %r12, %rax              /* i * nk */
        movq    -104(%rbp), %r14
        leaq    (%r14,%rax,8), %r14

        /* tmp[i][*] <- 0 */
        ZERO_ROW %r13, -56(%rbp)

        /* rdx walks the rows of B, rdi = nj*8 (row stride of B / tmp) */
        movq    -112(%rbp), %rdx
        movq    -56(%rbp), %rdi
        shlq    $3, %rdi

        xorq    %r15, %r15              /* k = 0 */
.Lp1_col:
        cmpq    -64(%rbp), %r15         /* k < nk ? */
        jge     .Lp1_next

        /* scalar = alpha * A[i][k] */
        vmulsd  (%r14,%r15,8), %xmm7, %xmm3

        /* tmp[i][*] += scalar * B[k][*] */
        AXPY_ROW %r13, %rdx, %xmm3, -56(%rbp)

        addq    %rdi, %rdx              /* next row of B */
        incq    %r15
        jmp     .Lp1_col

.Lp1_next:
        incq    %r12
        jmp     .Lp1_row

/* =================================================================== */
/*  PART 2 :  D = beta * D + tmp * C                                    */
/* =================================================================== */

.Lp2:
        xorq    %r12, %r12              /* i = 0 */
.Lp2_row:
        cmpq    -48(%rbp), %r12         /* i < ni ? */
        jge     .Ldone

        /* r13 = &D[i][0] */
        movq    -72(%rbp), %rax         /* nl */
        imulq   %r12, %rax              /* i * nl */
        movq    -128(%rbp), %r13
        leaq    (%r13,%rax,8), %r13

        /* r14 = &tmp[i][0] */
        movq    -56(%rbp), %rax         /* nj */
        imulq   %r12, %rax              /* i * nj */
        movq    -96(%rbp), %r14
        leaq    (%r14,%rax,8), %r14

        /* D[i][*] <- beta * D[i][*] */
        SCALE_ROW %r13, %xmm8, -72(%rbp)

        /* rdx walks the rows of C, rdi = nl*8 (row stride of C / D) */
        movq    -120(%rbp), %rdx
        movq    -72(%rbp), %rdi
        shlq    $3, %rdi

        xorq    %r15, %r15              /* k = 0 */
.Lp2_col:
        cmpq    -56(%rbp), %r15         /* k < nj ? */
        jge     .Lp2_next

        /* scalar = tmp[i][k] */
        vmovsd  (%r14,%r15,8), %xmm3

        /* D[i][*] += scalar * C[k][*] */
        AXPY_ROW %r13, %rdx, %xmm3, -72(%rbp)

        addq    %rdi, %rdx              /* next row of C */
        incq    %r15
        jmp     .Lp2_col

.Lp2_next:
        incq    %r12
        jmp     .Lp2_row

/* ============================ epilogue ============================== */

.Ldone:
        vzeroupper

        addq    $128, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        ret

        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
