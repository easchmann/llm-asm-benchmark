/*
 * bicg - BiCG kernel
 * void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
 */
    .text
    .globl  bicg
    .type   bicg, @function
    .align  16
bicg:
    /* ------------------------------------------------------------
     * Register map (System V AMD64 ABI)
     *   rdi = m
     *   rsi = n
     *   rdx = A
     *   rcx = s
     *   r8  = q
     *   r9  = p
     *   7th arg (r) on stack at 8(%rsp)
     * ------------------------------------------------------------ */

    /* Load r into r10 */
    mov     r10, 8(%rsp)          # r10 = r

    /* ------------------------------------------------------------
     * 1. Clear s[0..m-1] to zero
     * ------------------------------------------------------------ */
    xor     rax, rax              # j = 0
    mov     r11, rdi              # r11 = m
    and     r11, -4               # r11 = m & -4  (largest multiple of 4 <= m)
    vxorps  ymm0, ymm0, ymm0      # ymm0 = 0

clear_vec:
    cmp     rax, r11
    jge     clear_scl
    vmovupd [rcx + rax*8], ymm0   # store 4 zeros
    add     rax, 4
    jmp     clear_vec

clear_scl:
    cmp     rax, rdi
    jge     rows_loop
    vmovq   [rcx + rax*8], xmm0   # store one zero
    inc     rax
    jmp     clear_scl

    /* ------------------------------------------------------------
     * 2. Loop over rows i = 0 .. n-1
     *    rdx points to current row of A (advances by m*8 each iteration)
     *    r10 points to r[i]        (advances by 8)
     *    r8  points to q[i]        (advances by 8)
     * ------------------------------------------------------------ */
rows_loop:
    test    rsi, rsi
    jz      done

    /* Row i */
    vxorps  ymm2, ymm2, ymm2      # ymm2 = dot-product accumulator
    vbroadcastsd ymm3, [r10]      # ymm3 = r[i] broadcast

    xor     rax, rax              # j = 0

    /* ---- vector part (4 columns at a time) ---- */
vec_col_loop:
    cmp     rax, r11
    jge     reduce_accum

    vmovupd ymm4, [rdx + rax*8]          # A[i, j..j+3]
    vmovupd ymm5, [r9  + rax*8]          # p[j..j+3]
    vmulpd  ymm5, ymm4, ymm5             # ymm5 = A * p
    vaddpd  ymm2, ymm2, ymm5             # accumulate dot product

    vmulpd  ymm5, ymm4, ymm3             # ymm5 = A * r[i]
    vaddpd  ymm5, ymm5, [rcx + rax*8]    # ymm5 += s[j..j+3]
    vmovupd [rcx + rax*8], ymm5          # store back to s

    add     rax, 4
    jmp     vec_col_loop

    /* ---- reduce ymm2 to scalar in xmm2 ---- */
reduce_accum:
    vextractf128 xmm3, ymm2, 1           # upper half
    vaddpd  xmm2, xmm2, xmm3             # add upper to lower
    vhaddpd xmm2, xmm2, xmm2             # horizontal add -> sum in low 64 bits

    /* ---- scalar tail (remaining columns) ---- */
scl_col_loop:
    cmp     rax, rdi
    jge     store_q

    vmovsd  xmm4, [rdx + rax*8]          # A[i,j]
    vmulsd  xmm5, xmm4, [r9  + rax*8]    # A * p[j]
    vaddsd  xmm2, xmm2, xmm5             # accumulate

    vmulsd  xmm5, xmm4, [r10]            # A * r[i]
    vaddsd  xmm5, xmm5, [rcx + rax*8]    # + s[j]
    vmovsd  [rcx + rax*8], xmm5          # store s[j]

    inc     rax
    jmp     scl_col_loop

store_q:
    vmovsd  [r8], xmm2                   # q[i] = dot product

    /* Advance to next row */
    lea     rdx, [rdx + rdi*8]           # A += m*8 (next row)
    add     r10, 8                       # r++
    add     r8, 8                        # q++
    dec     rsi                          # n--
    jnz     rows_loop

done:
    vzeroupper
    ret

    .size   bicg, .-bicg
