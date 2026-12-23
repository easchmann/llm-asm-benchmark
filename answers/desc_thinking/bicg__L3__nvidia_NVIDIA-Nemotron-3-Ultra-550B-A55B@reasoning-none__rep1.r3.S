.global bicg
.type   bicg,@function
.align  16
bicg:
    /* ------------------------------------------------------------
     * Prologue: save callee-saved registers.
     * Stack alignment is preserved (6 * 8 = 48 bytes).
     * ---------------------------------------------------------- */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ------------------------------------------------------------
     * Argument assignment (System V AMD64 ABI):
     *   rdi = m (columns of A, length of s/p)
     *   rsi = n (rows of A,    length of q/r)
     *   rdx = A (n x m matrix, row-major)
     *   rcx = s (output, m elements)
     *   r8  = q (output, n elements)
     *   r9  = p (input,  m elements)
     *   56(%rsp) = r (input, n elements)  [return addr + 6 saved regs]
     * ---------------------------------------------------------- */
    movq    %rdi, %r13          /* m */
    movq    %rsi, %r14          /* n */
    movq    %rdx, %r12          /* A */
    movq    %rcx, %r15          /* s */
    movq    %r8,  %rbx          /* q */
    movq    %r9,  %rbp          /* p */
    movq    56(%rsp), %rdi      /* r */

    /* ============================================================
     * Part 1: s = A^T * r   (size m)
     * ------------------------------------------------------------
     * For each column j in 0..m-1:
     *   s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i]
     * Inner loop processes 2 rows at a time (SIMD width 4 doubles).
     * =========================================================== */
    xorq    %rax, %rax              /* col = 0 */
.Lcol_loop:
    cmpq    %r13, %rax
    jge     .Lcol_done

    vxorpd  %ymm0, %ymm0, %ymm0     /* accumulator = 0 */

    /* rsi = &A[0*m + col] */
    movq    %r12, %rsi
    addq    %rax, %rsi
    /* rdx = r (read-only, reload each column) */
    movq    %rdi, %rdx
    /* rcx = row_stride = m * 8 bytes */
    movq    %r13, %rcx
    salq    $3, %rcx

    /* Process two rows per iteration */
    movq    %r14, %r8
    shrq    $1, %r8                 /* n/2 */
    testq   %r8, %r8
    je      .Lcol_odd_check

.Lcol_row2_loop:
    /* Broadcast r[i] and r[i+1] to ymm registers */
    vmovsd  (%rdx), %xmm2           /* r[i] */
    vmovsd  8(%rdx), %xmm3          /* r[i+1] */
    vbroadcastsd %xmm2, %ymm2
    vbroadcastsd %xmm3, %ymm3

    /* Load 4 elements from row i and row i+1 at this column */
    vmovupd (%rsi), %ymm4           /* A[i  ][col .. col+3] */
    vmovupd (%rsi,%rcx), %ymm5      /* A[i+1][col .. col+3] */

    /* FMA: acc += r[i] * A[i] + r[i+1] * A[i+1] */
    vfmadd231pd %ymm4, %ymm2, %ymm0
    vfmadd231pd %ymm5, %ymm3, %ymm0

    /* Advance pointers */
    addq    $16, %rdx               /* r += 2 */
    addq    $2, %rsi                /* next column group in row i */
    addq    %rcx, %rsi              /* row i+1   */
    addq    %rcx, %rsi              /* row i+2 (start of next pair) */
    decq    %r8
    jne     .Lcol_row2_loop

.Lcol_odd_check:
    testb   $1, %r14b
    je      .Lcol_hsum

    /* One remaining row */
    vmovsd  (%rdx), %xmm2
    vbroadcastsd %xmm2, %ymm2
    vmovupd (%rsi), %ymm4
    vfmadd231pd %ymm4, %ymm2, %ymm0

.Lcol_hsum:
    /* Horizontal sum of ymm0 -> scalar */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%rax,8)    /* s[col] */

    incq    %rax
    jmp     .Lcol_loop

.Lcol_done:

    /* ============================================================
     * Part 2: q = A * p   (size n)
     * ------------------------------------------------------------
     * For each row i in 0..n-1:
     *   q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]
     * Standard row-major vectorized dot product.
     * =========================================================== */
    xorq    %rax, %rax              /* row = 0 */
.Lrow_loop:
    cmpq    %r14, %rax
    jge     .Lrow_done

    vxorpd  %ymm0, %ymm0, %ymm0     /* accumulator = 0 */

    /* rsi = &A[row*m] */
    movq    %r12, %rsi
    movq    %rax, %r8
    imulq   %r13, %r8               /* row * m */
    leaq    (%rsi,%r8,8), %rsi      /* A + row*m*8 */

    /* rdx = p (read-only, reload each row) */
    movq    %rbp, %rdx

    /* Vectorized loop: 4 doubles per iteration */
    movq    %r13, %r8
    shrq    $2, %r8                 /* m/4 */
    testq   %r8, %r8
    je      .Lrow_scalar

.Lrow_vec_loop:
    vmovupd (%rsi), %ymm2           /* A[row][j..j+3] */
    vmovupd (%rdx), %ymm3           /* p[j..j+3] */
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
    /* Horizontal sum of ymm0 -> scalar */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx,%rax,8)    /* q[row] */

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
