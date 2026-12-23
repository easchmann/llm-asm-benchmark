/* gesummv - x86-64, AVX/AVX2 (no AVX-512), System V ABI, AT&T syntax
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * Arguments:
 *   rdi  = n
 *   xmm0 = alpha          (kept unchanged throughout)
 *   xmm1 = beta           (kept unchanged throughout)
 *   rsi  = A              (advanced row by row)
 *   rdx  = B              (advanced row by row)
 *   rcx  = tmp
 *   r8   = x
 *   r9   = y
 *
 * Working registers:
 *   rax  = n & -4         (upper bound of the vectorized column loop)
 *   r10  = i              (row index)
 *   r11  = j              (column index)
 *   ymm2 = accumulator for A[i][*] * x[*]
 *   ymm3 = accumulator for B[i][*] * x[*]
 *   ymm4/ymm5 = temporaries
 *
 * Only caller-saved registers are used; nothing needs to be saved.
 */
    .text
    .globl  gesummv
    .type   gesummv, @function
gesummv:
    movq    %rdi, %rax              # rax = n
    andq    $-4, %rax               # rax = largest multiple of 4 <= n
    xorl    %r10d, %r10d            # i = 0

.Lrow_loop:
    cmpq    %rdi, %r10
    jge     .Lfinish

    vxorpd  %ymm2, %ymm2, %ymm2     # sumA = 0
    vxorpd  %ymm3, %ymm3, %ymm3     # sumB = 0
    xorl    %r11d, %r11d            # j = 0

    /* Vector part: process 4 columns per iteration (unaligned loads). */
.Lvec_loop:
    cmpq    %rax, %r11
    jge     .Lvec_done
    vmovupd (%r8,%r11,8), %ymm4     # x[j..j+3]
    vmovupd (%rsi,%r11,8), %ymm5    # A[i][j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2     # sumA lanes += A[i][j..j+3] * x[j..j+3]
    vmovupd (%rdx,%r11,8), %ymm5    # B[i][j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3     # sumB lanes += B[i][j..j+3] * x[j..j+3]
    addq    $4, %r11
    jmp     .Lvec_loop
.Lvec_done:

    /* Reduce ymm2 horizontally into scalar xmm2. */
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2     # fold upper 128 bits onto lower
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2     # fold the two remaining lanes

    /* Reduce ymm3 horizontally into scalar xmm3. */
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    /* Scalar tail: remaining n mod 4 columns (all columns when n < 4). */
.Lscalar_loop:
    cmpq    %rdi, %r11
    jge     .Lscalar_done
    vmovsd  (%r8,%r11,8), %xmm4     # x[j]
    vmulsd  (%rsi,%r11,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2     # sumA += A[i][j] * x[j]
    vmulsd  (%rdx,%r11,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3     # sumB += B[i][j] * x[j]
    incq    %r11
    jmp     .Lscalar_loop
.Lscalar_done:

    vmovsd  %xmm2, (%rcx,%r10,8)    # tmp[i] = sumA
    vmulsd  %xmm2, %xmm0, %xmm4     # xmm4 = alpha * sumA
    vmulsd  %xmm3, %xmm1, %xmm5     # xmm5 = beta * sumB
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9,%r10,8)     # y[i] = alpha*tmp[i] + beta*sumB

    leaq    (%rsi,%rdi,8), %rsi     # A row pointer += 8*n bytes
    leaq    (%rdx,%rdi,8), %rdx     # B row pointer += 8*n bytes
    incq    %r10
    jmp     .Lrow_loop

.Lfinish:
    vzeroupper                      # clean upper YMM state before returning
    ret
    .size   gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
