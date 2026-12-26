#include <sys/asm.h>

/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 * %rdi = m (columns)
 * %rsi = n (rows)
 * %rdx = A (n x m matrix, row-major)
 * %rcx = s (output, m elements)
 * %r8  = q (output, n elements)
 * %r9  = p (input, m elements)
 * 8(%rsp) = r (input, n elements)
 */
.global bicg
.type   bicg,@function
.align  16
bicg:
    /* ------------------------------------------------------------
     * Prologue: save callee-saved registers that we will use.
     * ---------------------------------------------------------- */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ------------------------------------------------------------
     * Argument shuffle into stable registers.
     * ---------------------------------------------------------- */
    movq    %rdi, %r13          /* m (columns) */
    movq    %rsi, %r14          /* n (rows)    */
    movq    %rdx, %r12          /* A           */
    movq    %rcx, %r15          /* s (output)  */
    movq    %r8,  %rbx          /* q (output)  */
    movq    %r9,  %rbp          /* p (input)   */
    movq    8(%rsp), %rdi       /* r (input)   */

    /* ============================================================
     * Part 1: s = A^T * r   (size m)
     * ------------------------------------------------------------
     * We compute one column of A (i.e. one element of s) per outer
     * iteration.  Inner loop processes 4 doubles at a time with
     * 256-bit AVX loads.
     * =========================================================== */
    xorq    %rax, %rax          /* col = 0 */
.Lcol_loop:
    cmpq    %r13, %rax
    jge     .Lcol_done

    vxorpd  %ymm0, %ymm0, %ymm0 /* sum4 = 0 */
    vxorpd  %ymm1, %ymm1, %ymm1 /* sum4_2 = 0 (for unrolling) */

    movq    %r12, %rsi          /* A base */
    addq    %rax, %rsi          /* A + col (start of this column) */
    movq    %rdi, %rdx          /* r base */
    movq    %r13, %rcx          /* m (stride in doubles) */
    leaq    (%rcx,%rcx,8), %rcx /* m*9? wait, stride is m elements = m*8 bytes */
    salq    $3, %rcx            /* row_stride = m * 8 bytes */

    /* We will unroll by 2 rows to hide latency */
    movq    %r14, %r8           /* n rows */
    shrq    $1, %r8             /* n/2 */
    testq   %r8, %r8
    je      .Lcol_odd_check

.Lcol_row2_loop:
    /* Load r[i] and r[i+1] */
    vmovsd  (%rdx), %xmm2       /* r[i]   */
    vmovsd  8(%rdx), %xmm3      /* r[i+1] */
    vbroadcastsd %xmm2, %ymm2   /* broadcast r[i]   */
    vbroadcastsd %xmm3, %ymm3   /* broadcast r[i+1] */

    /* Load A[i*m + col .. +3] and A[(i+1)*m + col .. +3] */
    vmovupd (%rsi), %ymm4       /* A[i  ][col:col+3] */
    vmovupd (%rsi,%rcx), %ymm5  /* A[i+1][col:col+3] */

    /* FMA: sum += r * A */
    vfmadd231pd %ymm4, %ymm2, %ymm0
    vfmadd231pd %ymm5, %ymm3, %ymm1

    addq    $16, %rdx           /* r += 2 */
    addq    $16, %rsi           /* A pointer to next row pair? Wait, rsi moves by row_stride*2? */
    /* Actually, rsi points to row i. Next row i+2 is rsi + 2*row_stride */
    addq    %rcx, %rsi          /* rsi += row_stride (now at row i+1) */
    addq    %rcx, %rsi          /* rsi += row_stride (now at row i+2) */
    /* But we loaded row i and i+1 using (%rsi) and (%rsi,%rcx).
     * After loads, rsi is at row i. To get to row i+2, add 2*row_stride.
     */
    decq    %r8
    jne     .Lcol_row2_loop

.Lcol_odd_check:
    testb   $1, %r14b
    je      .Lcol_hsum

    /* One remaining row */
    vmovsd  (%rdx), %xmm2       /* r[i] */
    vbroadcastsd %xmm2, %ymm2
    vmovupd (%rsi), %ymm4       /* A[i][col:col+3] */
    vfmadd231pd %ymm4, %ymm2, %ymm0

.Lcol_hsum:
    /* Horizontal sum of ymm0 and ymm1 */
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%rax,8)  /* s[col] = sum */

    incq    %rax
    jmp     .Lcol_loop

.Lcol_done:

    /* ============================================================
     * Part 2: q = A * p   (size n)
     * ------------------------------------------------------------
     * Standard row-major matrix-vector multiply.
     * Each row i produces q[i] = sum_j A[i*m+j] * p[j]
     * =========================================================== */
    xorq    %rax, %rax          /* row = 0 */
.Lrow_loop:
    cmpq    %r14, %rax
    jge     .Lrow_done

    vxorpd  %ymm0, %ymm0, %ymm0 /* sum4 = 0 */
    vxorpd  %ymm1, %ymm1, %ymm1 /* sum4_2 = 0 */

    movq    %r12, %rsi          /* A base */
    movq    %r13, %rcx          /* m */
    salq    $3, %rcx            /* row_stride = m*8 */
    imulq   %rcx, %rax          /* row * row_stride */
    addq    %rax, %rsi          /* A + row*m */
    movq    %rbp, %rdx          /* p base */
    xorq    %rcx, %rcx          /* col = 0 */

    /* Vectorized loop: 4 doubles per iteration */
    movq    %r13, %r8
    shrq    $2, %r8             /* m/4 */
    testq   %r8, %r8
    je      .Lrow_scalar

.Lrow_vec_loop:
    vmovupd (%rsi), %ymm2       /* A[i][j:j+3] */
    vmovupd (%rdx), %ymm3       /* p[j:j+3]    */
    vfmadd231pd %ymm2, %ymm3, %ymm0
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %r8
    jne     .Lrow_vec_loop

.Lrow_scalar:
    /* Remainder (m % 4) */
    movq    %r13, %r8
    andq    $3, %r8
    testq   %r8, %r8
    je      .Lrow_hsum

.Lrow_scalar_loop:
    vmovsd  (%rsi), %xmm2
    vmovsd  (%rdx), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r8
    jne     .Lrow_scalar_loop

.Lrow_hsum:
    /* Horizontal sum of ymm0 (ymm1 is zero) */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx,%rax,8)  /* q[row] = sum */

    incq    %rax
    jmp     .Lrow_loop

.Lrow_done:

    /* ------------------------------------------------------------
     * Epilogue
     * ---------------------------------------------------------- */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size   bicg, .-bicg
