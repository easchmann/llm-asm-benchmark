/*
 * bicg - BiCG kernel
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 */
    .text
    .globl  bicg
    .type   bicg, @function
    .align  16
bicg:
    /* ------------------------------------------------------------
     * Register map (System V AMD64 ABI)
     *   rdi = m (columns)
     *   rsi = n (rows)
     *   rdx = A (matrix, row-major, leading dimension m)
     *   rcx = s (output, size m)
     *   r8  = q (output, size n)
     *   r9  = p (input, size m)
     *   7th arg r (input, size n) on stack at 8(%rsp)
     * ------------------------------------------------------------ */

    /* Load r into r10 */
    movq    8(%rsp), %r10           # r10 = r

    /* ------------------------------------------------------------
     * 1. Clear s[0..m-1] to zero (SSE2: 128-bit = 2 doubles)
     * ------------------------------------------------------------ */
    xorq    %rax, %rax              # j = 0
    movq    %rdi, %r11              # r11 = m
    andq    $-2, %r11               # r11 = m & -2  (largest multiple of 2 <= m)
    vxorps  %xmm0, %xmm0, %xmm0     # xmm0 = 0

clear_vec:
    cmpq    %rax, %r11
    jge     clear_scl
    vmovupd %xmm0, (%rcx,%rax,8)    # store 2 zeros
    addq    $2, %rax
    jmp     clear_vec

clear_scl:
    cmpq    %rax, %rdi
    jge     rows_loop
    vmovsd  %xmm0, (%rcx,%rax,8)    # store one zero
    incq    %rax
    jmp     clear_scl

    /* ------------------------------------------------------------
     * 2. Loop over rows i = 0 .. n-1
     *    rdx points to current row of A (advances by m*8 each iteration)
     *    r10 points to r[i]           (advances by 8)
     *    r8  points to q[i]           (advances by 8)
     * ------------------------------------------------------------ */
rows_loop:
    testq   %rsi, %rsi
    jz      done

    /* Row i */
    vxorps      %xmm2, %xmm2, %xmm2      # xmm2 = dot-product accumulator (2 doubles)
    vmovsd      (%r10), %xmm3            # load r[i]
    vunpcklpd   %xmm3, %xmm3, %xmm3      # broadcast r[i] to both lanes of xmm3

    xorq    %rax, %rax              # j = 0

    /* ---- vector part (2 columns at a time) ---- */
vec_col_loop:
    cmpq    %rax, %r11
    jge     reduce_accum

    vmovupd (%rdx,%rax,8), %xmm4          # A[i, j..j+1]
    vmovupd (%r9,%rax,8), %xmm5           # p[j..j+1]
    vmulpd  %xmm4, %xmm5, %xmm5           # xmm5 = A * p
    vaddpd  %xmm5, %xmm2, %xmm2           # accumulate dot product

    vmulpd  %xmm4, %xmm3, %xmm5           # xmm5 = A * r[i]
    vaddpd  (%rcx,%rax,8), %xmm5, %xmm5   # xmm5 += s[j..j+1]
    vmovupd %xmm5, (%rcx,%rax,8)          # store back to s

    addq    $2, %rax
    jmp     vec_col_loop

    /* ---- reduce xmm2 to scalar in xmm2 (low 64 bits) ---- */
reduce_accum:
    vhaddpd %xmm2, %xmm2, %xmm2           # horizontal add -> sum in low 64 bits

    /* ---- scalar tail (remaining columns) ---- */
scl_col_loop:
    cmpq    %rax, %rdi
    jge     store_q

    vmovsd  (%rdx,%rax,8), %xmm4          # A[i,j]
    vmulsd  (%r9,%rax,8), %xmm4, %xmm5    # A * p[j]
    vaddsd  %xmm5, %xmm2, %xmm2           # accumulate

    vmulsd  %xmm3, %xmm4, %xmm5           # A * r[i] (xmm3 has r[i] in low lane)
    vaddsd  (%rcx,%rax,8), %xmm5, %xmm5   # + s[j]
    vmovsd  %xmm5, (%rcx,%rax,8)          # store s[j]

    incq    %rax
    jmp     scl_col_loop

store_q:
    vmovsd  %xmm2, (%r8)                  # q[i] = dot product

    /* Advance to next row */
    leaq    (%rdx,%rdi,8), %rdx           # A += m*8 (next row)
    addq    $8, %r10                      # r++
    addq    $8, %r8                       # q++
    decq    %rsi                          # n--
    jnz     rows_loop

done:
    vzeroupper
    ret

    .size   bicg, .-bicg
