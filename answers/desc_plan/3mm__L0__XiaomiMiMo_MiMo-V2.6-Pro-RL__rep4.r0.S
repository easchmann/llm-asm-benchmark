/*
 * mm3(long ni, long nj, long nk, long nl, long nm,
 *     double *E, const double *A, const double *B, double *F,
 *     const double *C, const double *D, double *G)
 *
 *   E = A*B      (ni x nj) = (ni x nk) * (nk x nj)
 *   F = C*D      (nj x nl) = (nj x nm) * (nm x nl)
 *   G = E*F      (ni x nl) = (ni x nj) * (nj x nl)
 *
 * All matrices are row-major.  E and F are scratch (their final contents do
 * not matter), G is the output.  System V AMD64 ABI, AT&T syntax, GNU as.
 * Uses AVX (AVX2 only for vbroadcastsd).  Leaf function: no calls at all.
 */

    .text
    .p2align 4
    .globl mm3
    .type  mm3, @function

/*
 * mm3gemm X, Y, Z, P, Q, R
 *   Z (P x R) = X (P x Q) * Y (Q x R), row-major.
 *   Every parameter is a memory operand that holds either a base pointer or
 *   a dimension.  The macro only expands text, it emits no calls.
 *
 * Register use:
 *   r15 = q  (k count)                  rcx  = byte stride of one X row (q*8)
 *   r8  = byte stride of one Y row (=r*8), also the byte stride of one Z row
 *   rax = xrow        (X[i,0])
 *   rdi = zptr        (next Z element to store)
 *   rsi = yblock      (Y[0,j] of the current column block)
 *   r10 = yptr        (Y[k,j] walk inside the k loop)
 *   rbx = xptr        (X[i,k] walk inside the k loop)
 *   r13 = k countdown r12 = rows left   r9 = columns left in bytes
 *   r11 = Y base (constant per phase)
 */
    .macro mm3gemm X, Y, Z, P, Q, R

    mov     \Q, %r15
    lea     (,%r15,8), %rcx          /* X row stride  = q*8 */
    mov     \R, %rdx
    lea     (,%rdx,8), %r8           /* Y row stride = Z row stride = r*8 */
    mov     \X, %rax                 /* xrow   */
    mov     \Y, %r11                 /* y base */
    mov     \Z, %rdi                 /* zptr   */
    mov     \P, %r12                 /* rows_left = p (>= 1) */

/* ---- row loop ------------------------------------------------------- */
1:
    mov     %r11, %rsi               /* restart Y at column 0 of the row */
    mov     %r8, %r9                 /* columns still to do, in bytes */

    /* ---- 16 columns at a time (4 x 4 doubles) ---------------------- */
    cmp     $128, %r9
    jb      3f
2:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    mov     %rax, %rbx               /* xptr = xrow  */
    mov     %rsi, %r10               /* yptr = yblock */
    mov     %r15, %r13               /* k count = q  */
10:
    vbroadcastsd (%rbx), %ymm4       /* X[i,k] */
    vmovupd 0(%r10),  %ymm5          /* Y[k, j .. j+3]   */
    vmovupd 32(%r10), %ymm6          /* Y[k, j+4 .. j+7] */
    vmovupd 64(%r10), %ymm7          /* Y[k, j+8 .. j+11] */
    vmovupd 96(%r10), %ymm9          /* Y[k, j+12 .. j+15] */
    vmulpd  %ymm4, %ymm5, %ymm5
    vmulpd  %ymm4, %ymm6, %ymm6
    vmulpd  %ymm4, %ymm7, %ymm7
    vmulpd  %ymm4, %ymm9, %ymm9
    vaddpd  %ymm5, %ymm0, %ymm0
    vaddpd  %ymm6, %ymm1, %ymm1
    vaddpd  %ymm7, %ymm2, %ymm2
    vaddpd  %ymm9, %ymm3, %ymm3
    add     $8, %rbx                 /* xptr += 8          */
    add     %r8, %r10                /* yptr += r*8        */
    dec     %r13
    jnz     10b
    vmovupd %ymm0, 0(%rdi)           /* Z[i, j .. j+15] */
    vmovupd %ymm1, 32(%rdi)
    vmovupd %ymm2, 64(%rdi)
    vmovupd %ymm3, 96(%rdi)
    add     $128, %rsi
    add     $128, %rdi
    sub     $128, %r9
3:
    cmp     $128, %r9
    jae     2b

    /* ---- 4 columns at a time --------------------------------------- */
    cmp     $32, %r9
    jb      5f
4:
    vxorpd  %ymm0, %ymm0, %ymm0
    mov     %rax, %rbx
    mov     %rsi, %r10
    mov     %r15, %r13
11:
    vbroadcastsd (%rbx), %ymm4       /* X[i,k] */
    vmovupd (%r10), %ymm5            /* Y[k, j .. j+3] */
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    add     $8, %rbx
    add     %r8, %r10
    dec     %r13
    jnz     11b
    vmovupd %ymm0, (%rdi)            /* Z[i, j .. j+3] */
    add     $32, %rsi
    add     $32, %rdi
    sub     $32, %r9
5:
    cmp     $32, %r9
    jae     4b

    /* ---- 1..3 scalar columns --------------------------------------- */
    test    %r9, %r9
    jz      7f
6:
    vxorpd  %xmm0, %xmm0, %xmm0
    mov     %rax, %rbx
    mov     %rsi, %r10
    mov     %r15, %r13
12:
    vmovsd  (%rbx), %xmm2            /* X[i,k] */
    vmulsd  (%r10), %xmm2, %xmm2     /* X[i,k] * Y[k,j] */
    vaddsd  %xmm2, %xmm0, %xmm0
    add     $8, %rbx
    add     %r8, %r10
    dec     %r13
    jnz     12b
    vmovsd  %xmm0, (%rdi)            /* Z[i,j] */
    add     $8, %rsi
    add     $8, %rdi
    sub     $8, %r9
    jnz     6b
7:
    add     %rcx, %rax               /* next row of X */
    dec     %r12
    jnz     1b

    .endm

/* -------------------------------------------------------------------- */
mm3:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $56, %rsp

    /* Register arguments: spill now, everything else is free scratch. */
    mov     %rdi, -48(%rbp)          /* ni */
    mov     %rsi, -56(%rbp)          /* nj */
    mov     %rdx, -64(%rbp)          /* nk */
    mov     %rcx, -72(%rbp)          /* nl */
    mov     %r8,  -80(%rbp)          /* nm */
    mov     %r9,  -88(%rbp)          /* E  */
    /*
     * Stack arguments, reachable through %rbp for the whole function:
     *   16(%rbp)=A  24(%rbp)=B  32(%rbp)=F
     *   40(%rbp)=C  48(%rbp)=D  56(%rbp)=G
     */

    /* E = A * B : p=ni, q=nk, r=nj */
    mm3gemm 16(%rbp), 24(%rbp), -88(%rbp), -48(%rbp), -64(%rbp), -56(%rbp)

    /* F = C * D : p=nj, q=nm, r=nl */
    mm3gemm 40(%rbp), 48(%rbp), 32(%rbp), -56(%rbp), -80(%rbp), -72(%rbp)

    /* G = E * F : p=ni, q=nj, r=nl */
    mm3gemm -88(%rbp), 32(%rbp), 56(%rbp), -48(%rbp), -56(%rbp), -72(%rbp)

    vzeroupper
    add     $56, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
