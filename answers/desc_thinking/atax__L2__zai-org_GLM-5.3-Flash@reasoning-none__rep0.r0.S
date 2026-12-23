/*
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 *   y = A^T * (A * x)   with A an m x n row-major matrix (A[i*n + j])
 *
 *   Step 1 (tmp = A*x):    tmp[i] = sum_j A[i*n+j] * x[j]
 *   Step 2 (y = A^T*tmp):  y[j]   = sum_i A[i*n+j] * tmp[i]
 *          performed as y[j] += tmp[i] * A[i][j], row by row, after
 *          zeroing y (its initial contents are undefined).
 *
 * GNU assembler, AT&T syntax, System V AMD64 (Linux).
 * Uses only AVX (256-bit) FP instructions - no FMA3, no AVX-512.
 */

        .text
        .globl  atax
        .type   atax, @function
        .p2align 4
atax:
        /* args: %rdi=m  %rsi=n  %rdx=A  %rcx=x  %r8=y  %r9=tmp */
        push    %rbx
        push    %r12
        push    %r15

        mov     %rdi, %r12             /* keep m (phase 1 consumes %rdi) */
        mov     %r9,  %r15             /* keep base of tmp               */
        mov     %rdx, %rbx             /* running row pointer into A     */

/* ----------------------------- phase 1: tmp = A*x ------------------------------ */
.Lp1_row:
        vxorpd  %ymm0, %ymm0, %ymm0    /* accumulator, low two lanes   */
        vxorpd  %ymm1, %ymm1, %ymm1    /* accumulator, high two lanes  */
        mov     %rbx, %r10             /* current row of A             */
        mov     %rcx, %r11             /* x - reset for each row       */
        mov     %rsi, %rax
        shr     $2,  %rax              /* number of 4-double blocks    */
.Lp1_vec:
        cmp     $2,  %rax
        jb      .Lp1_single
        vmovupd (%r10),  %ymm2
        vmovupd (%r11),  %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd 32(%r10), %ymm2
        vmovupd 32(%r11), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        add     $64, %r10
        add     $64, %r11
        sub     $2,  %rax
        jnz     .Lp1_vec
        jmp     .Lp1_fin
.Lp1_single:
        test    %rax, %rax
        je      .Lp1_fin
        vmovupd (%r10), %ymm2
        vmovupd (%r11), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        add     $32, %r10
        add     $32, %r11
.Lp1_fin:
        vaddpd  %ymm1, %ymm0, %ymm0    /* merge the two accumulators   */
        mov     %rsi, %rax
        and     $3,  %rax              /* n % 4 leftover elements      */
        je      .Lp1_hsum
.Lp1_scalar:
        vmovsd  (%r10), %xmm2
        vmulsd  (%r11), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        add     $8, %r10
        add     $8, %r11
        dec     %rax
        jnz     .Lp1_scalar
.Lp1_hsum:
        /* horizontal sum of %ymm0 -> tmp[i] */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r9)
        lea     (%rbx,%rsi,8), %rbx    /* advance one row of A */
        add     $8, %r9
        dec     %rdi
        jnz     .Lp1_row

/* ---------------------------- phase 2: y = A^T * tmp ---------------------------- */
        mov     %r12, %rdi             /* m                    */
        mov     %r15, %r9              /* tmp - read from base */
        mov     %rdx, %rbx             /* A - first row again  */

        /* zero y[0..n) first (initial contents are undefined) */
        vxorpd  %ymm0, %ymm0, %ymm0
        mov     %r8,  %r10
        mov     %rsi, %rax
        and     $-4, %rax
        lea     (%r8,%rax,8), %rax     /* end of the 4-multiple zero part */
.Lzero_vec:
        cmp     %rax, %r10
        jae     .Lzero_tail
        vmovupd %ymm0, (%r10)
        add     $32, %r10
        jmp     .Lzero_vec
.Lzero_tail:
        mov     %rsi, %rax
        and     $3,  %rax
        je      .Lp2_row
        vxorpd  %xmm1, %xmm1, %xmm1
.Lzero_scalar:
        vmovsd  %xmm1, (%r10)
        add     $8, %r10
        dec     %rax
        jnz     .Lzero_scalar

.Lp2_row:
        mov     %r8,  %r11             /* y - reset for each row      */
        mov     %rbx, %r10             /* current row of A            */
        vmovddup (%r9),  %ymm4         /* broadcast tmp[i] to 4 lanes */
        vmovsd  (%r9),  %xmm5          /* tmp[i] as scalar            */
        mov     %rsi, %rax
        shr     $2,  %rax
.Lp2_vec:
        cmp     $2,  %rax
        jb      .Lp2_single
        vmovupd (%r10),  %ymm0
        vmovupd 32(%r10), %ymm1
        vmulpd  %ymm4, %ymm0, %ymm0
        vmulpd  %ymm4, %ymm1, %ymm1
        vmovupd (%r11),  %ymm2
        vmovupd 32(%r11), %ymm3
        vaddpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm1, %ymm3, %ymm3
        vmovupd %ymm2, (%r11)
        vmovupd %ymm3, 32(%r11)
        add     $64, %r10
        add     $64, %r11
        sub     $2,  %rax
        jnz     .Lp2_vec
        jmp     .Lp2_fin
.Lp2_single:
        test    %rax, %rax
        je      .Lp2_fin
        vmovupd (%r10), %ymm0
        vmulpd  %ymm4, %ymm0, %ymm0
        vmovupd (%r11), %ymm1
        vaddpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%r11)
        add     $32, %r10
        add     $32, %r11
.Lp2_fin:
        mov     %rsi, %rax
        and     $3,  %rax
        je      .Lp2_next
.Lp2_scalar:
        vmovsd  (%r10), %xmm0
        vmulsd  %xmm5, %xmm0, %xmm0
        vaddsd  (%r11), %xmm0, %xmm0
        vmovsd  %xmm0, (%r11)
        add     $8, %r10
        add     $8, %r11
        dec     %rax
        jnz     .Lp2_scalar
.Lp2_next:
        lea     (%rbx,%rsi,8), %rbx    /* advance one row of A */
        add     $8, %r9
        dec     %rdi
        jnz     .Lp2_row

        vzeroupper
        pop     %r15
        pop     %r12
        pop     %rbx
        ret

        .size   atax, .-atax
        .section .note.GNU-stack,"",@progbits
