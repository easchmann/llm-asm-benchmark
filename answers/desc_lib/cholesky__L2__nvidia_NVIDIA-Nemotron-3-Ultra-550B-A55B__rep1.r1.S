/* Cholesky decomposition in x86-64 assembly with AVX2.
 * Computes A = L L^T where L is lower triangular with positive diagonal.
 * Only lower triangular part of A (i >= j) is read.
 * On success, returns 0 and overwrites lower triangle with L.
 * On failure (not positive definite), returns k+1 for the smallest k
 * where the leading (k+1)x(k+1) submatrix is not positive definite.
 *
 * Arguments:
 *   rdi = n (long, n >= 1)
 *   rsi = A (double*, row-major n x n matrix)
 * Return:
 *   rax = 0 on success, k+1 on failure.
 */

.section .text
.align 16
.globl cholesky
.type cholesky, @function
cholesky:
.cfi_startproc
    pushq   %rbx                    # save callee-saved register
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16

    movq    %rdi, %r10              # r10 = n
    testq   %r10, %r10
    jle     .Lsuccess               # n <= 0 (should not happen per spec)

    xorq    %r8, %r8                # r8 = k = 0

.Lk_loop:
    cmpq    %r8, %r10
    jge     .Lsuccess               # k >= n -> done

    /* Compute row_k = A + k*n */
    movq    %r8, %rbx
    imulq   %r10, %rbx              # rbx = k * n
    leaq    (%rsi,%rbx,8), %rbx     # rbx = &A[k][0]

    /* Load diagonal element A[k][k] */
    vmovsd  (%rbx,%r8,8), %xmm0     # xmm0 = A[k][k]

    /* Dot product of row_k[0..k-1] with itself */
    vxorpd  %ymm2, %ymm2, %ymm2     # ymm2 = 0 (accumulator)
    xorq    %r9, %r9                # r9 = j = 0
    movq    %r8, %rcx
    andq    $-4, %rcx               # rcx = k & ~3 (largest multiple of 4 <= k)
    testq   %rcx, %rcx
    jz      .Ldiag_scalar

.Ldiag_vec:
    vmovupd (%rbx,%r9,8), %ymm0     # load 4 elements from row_k
    vmulpd  %ymm0, %ymm0, %ymm0     # square
    vaddpd  %ymm0, %ymm2, %ymm2     # accumulate
    addq    $4, %r9
    cmpq    %r9, %rcx
    jne     .Ldiag_vec

.Ldiag_scalar:
    /* Reduce ymm2 (4 doubles) to scalar in xmm2 */
    vhaddpd %ymm2, %ymm2, %ymm2     # pairwise add in each 128-bit lane
    vextractf128 $0, %ymm2, %xmm2   # low 128 bits
    vextractf128 $1, %ymm2, %xmm3   # high 128 bits
    vaddpd  %xmm3, %xmm2, %xmm2     # sum both lanes -> total sum in xmm2

    cmpq    %r9, %r8
    jge     .Ldiag_done

.Ldiag_scalar_loop:
    vmovsd  (%rbx,%r9,8), %xmm3
    vmulsd  %xmm3, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %r9
    cmpq    %r9, %r8
    jl      .Ldiag_scalar_loop

.Ldiag_done:
    /* xmm2 holds dot product */
    vsubsd  %xmm2, %xmm0, %xmm0     # xmm0 = diag - dot

    /* Check positive definiteness: xmm0 <= 0 ? */
    vxorpd  %xmm3, %xmm3, %xmm3     # zero
    vucomisd %xmm3, %xmm0
    jbe     .Lnot_pd                # if <= 0 (or NaN) -> not positive definite

    /* Compute sqrt and store L[k][k] */
    vsqrtsd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx,%r8,8)     # store L[k][k]

    /* Save L[k][k] for division in off-diagonal loop */
    vmovapd %xmm0, %xmm15           # use vmovapd for register-to-register

    /* Off-diagonal loop: i = k+1 .. n-1 */
    leaq    1(%r8), %r11            # r11 = i = k+1
    cmpq    %r11, %r10
    jle     .Lnext_k                # no off-diagonal elements

.Li_loop:
    /* row_i = A + i*n */
    movq    %r11, %rdx
    imulq   %r10, %rdx              # rdx = i * n
    leaq    (%rsi,%rdx,8), %rdx     # rdx = &A[i][0]

    /* Load A[i][k] */
    vmovsd  (%rdx,%r8,8), %xmm1     # xmm1 = A[i][k]

    /* Dot product of row_i[0..k-1] and row_k[0..k-1] */
    vxorpd  %ymm3, %ymm3, %ymm3     # ymm3 = 0
    xorq    %r9, %r9                # j = 0
    movq    %r8, %rcx
    andq    $-4, %rcx
    testq   %rcx, %rcx
    jz      .Loff_scalar

.Loff_vec:
    vmovupd (%rbx,%r9,8), %ymm0     # row_k
    vmovupd (%rdx,%r9,8), %ymm4     # row_i
    vmulpd  %ymm4, %ymm0, %ymm0     # multiply
    vaddpd  %ymm0, %ymm3, %ymm3     # accumulate
    addq    $4, %r9
    cmpq    %r9, %rcx
    jne     .Loff_vec

.Loff_scalar:
    /* Reduce ymm3 to scalar in xmm3 */
    vhaddpd %ymm3, %ymm3, %ymm3
    vextractf128 $0, %ymm3, %xmm3
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3

    cmpq    %r9, %r8
    jge     .Loff_done

.Loff_scalar_loop:
    vmovsd  (%rbx,%r9,8), %xmm4
    vmovsd  (%rdx,%r9,8), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    incq    %r9
    cmpq    %r9, %r8
    jl      .Loff_scalar_loop

.Loff_done:
    /* xmm3 holds dot product */
    vsubsd  %xmm3, %xmm1, %xmm1     # xmm1 = A[i][k] - dot
    vdivsd  %xmm15, %xmm1, %xmm1    # xmm1 /= L[k][k]
    vmovsd  %xmm1, (%rdx,%r8,8)     # store L[i][k]

    incq    %r11
    cmpq    %r11, %r10
    jl      .Li_loop

.Lnext_k:
    incq    %r8
    jmp     .Lk_loop

.Lnot_pd:
    /* Return k+1 */
    leaq    1(%r8), %rax
    popq    %rbx
    .cfi_def_cfa_offset 8
    ret

.Lsuccess:
    xorq    %rax, %rax
    popq    %rbx
    .cfi_def_cfa_offset 8
    ret
.cfi_endproc

.size cholesky, .-cholesky
