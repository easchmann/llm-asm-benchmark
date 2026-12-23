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
     * 1. Clear s[0..m-1] to zero
     * ------------------------------------------------------------ */
    xorq    %rax, %rax              # j = 0
    movq    %rdi, %r11              # r11 = m
    andq    $-4, %r11               # r11 = m & -4  (largest multiple of 4 <= m)
    vxorps  %ymm0, %ymm0, %ymm0     # ymm0 = 0

clear_vec:
    cmpq    %rax, %r11
    jge     clear_scl
    vmovupd %ymm0, (%rcx,%rax,8)    # store 4 zeros
    addq    $4, %rax
    jmp     clear_vec

clear_scl:
    cmpq    %rax, %rdi
    jge     rows_loop
    vmovq   %xmm0, (%rcx,%rax,8)    # store one zero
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
    vxorps      %ymm2, %ymm2, %ymm2      # ymm2 = dot-product accumulator
    vbroadcastsd (%r10), %ymm3           # ymm3 = r[i] broadcast
    vmovsd      %xmm3, %xmm6             # xmm6 = scalar r[i] (low 64 bits of ymm3)

    xorq    %rax, %rax              # j = 0

    /* ---- vector part (4 columns at a time) ---- */
vec_col_loop:
    cmpq    %rax, %r11
    jge     reduce_accum

    vmovupd (%rdx,%rax,8), %ymm4          # A[i, j..j+3]
    vmovupd (%r9,%rax,8), %ymm5           # p[j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5           # ymm5 = A * p
    vaddpd  %ymm5, %ymm2, %ymm2           # accumulate dot product

    vmulpd  %ymm4, %ymm3, %ymm5           # ymm5 = A * r[i]
    vaddpd  (%rcx,%rax,8), %ymm5, %ymm5   # ymm5 += s[j..j+3]
    vmovupd %ymm5, (%rcx,%rax,8)          # store back to s

    addq    $4, %rax
    jmp     vec_col_loop

    /* ---- reduce ymm2 to scalar in xmm2 ---- */
reduce_accum:
    vextractf128 $1, %ymm2, %xmm3         # upper half
    vaddpd  %xmm3, %xmm2, %xmm2           # add upper to lower
    vhaddpd %xmm2, %xmm2, %xmm2           # horizontal add -> sum in low 64 bits

    /* ---- scalar tail (remaining columns) ---- */
scl_col_loop:
    cmpq    %rax, %rdi
    jge     store_q

    vmovsd  (%rdx,%rax,8), %xmm4          # A[i,j]
    vmulsd  (%r9,%rax,8), %xmm4, %xmm5    # A * p[j]
    vaddsd  %xmm5, %xmm2, %xmm2           # accumulate

    vmulsd  %xmm6, %xmm4, %xmm5           # A * r[i] (use broadcasted scalar)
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
