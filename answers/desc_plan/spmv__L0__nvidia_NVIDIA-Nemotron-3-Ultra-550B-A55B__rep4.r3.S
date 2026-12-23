/* spmv.s - Sparse matrix-vector multiplication (CSR) using AVX2
 *
 * void spmv(long nrows, long ncols, const long *rowptr,
 *           const long *col, const double *val,
 *           const double *x, double *y);
 *
 * System V AMD64 ABI, GNU assembler, AT&T syntax.
 */

.section .text
.global spmv
.type spmv, @function

spmv:
    /* ------------------------------------------------------------
     * Prologue: load arguments into working registers
     * ------------------------------------------------------------ */
    mov     8(%rsp), %r10          # y (7th argument on stack)
    mov     %rdx, %r11             # r11 = rowptr base
    test    %rdi, %rdi             # nrows
    jz      .Lreturn               # (spec guarantees nrows>=1, but be safe)

    /* Create a mask of all ones for gather instructions */
    vpcmpeqd %ymm4, %ymm4, %ymm4   # ymm4 = all ones (mask for vpgatherqq)

    /* ------------------------------------------------------------
     * Outer loop over rows
     * ------------------------------------------------------------ */
.Louter_loop:
    mov     (%r11), %rax           # row_start = rowptr[i]
    mov     8(%r11), %rsi          # row_end   = rowptr[i+1]
    add     $8, %r11               # advance rowptr pointer for next iteration
    mov     %rax, %rdx             # k = row_start
    vxorpd  %ymm0, %ymm0, %ymm0    # clear vector accumulator (4 doubles)

    /* ------------------------------------------------------------
     * Vectorised inner loop: process 4 nonzeros per iteration
     * ------------------------------------------------------------ */
.Lvector_loop:
    lea     -4(%rsi), %rax         # rax = row_end - 4
    cmp     %rdx, %rax             # compare k with row_end-4
    jl      .Lscalar_cleanup       # if k > row_end-4, exit vector loop

    /* Load 4 column indices (int64) */
    vmovdqu (%rcx, %rdx, 8), %ymm2
    /* Gather 4 x[col] values using mask ymm4 (vpgatherqq for 64-bit indices) */
    vpgatherqq (%r9, %ymm2, 8), %ymm4, %ymm3
    /* Load 4 matrix values */
    vmovupd (%r8, %rdx, 8), %ymm1
    /* Multiply and accumulate */
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    add     $4, %rdx               # k += 4
    cmp     %rdx, %rax             # while k <= row_end-4
    jge     .Lvector_loop

    /* ------------------------------------------------------------
     * Horizontal reduction of ymm0 -> xmm0 (scalar sum)
     * ------------------------------------------------------------ */
.Lscalar_cleanup:
    vextractf128 $1, %ymm0, %xmm1  # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0    # add low + high
    vhaddpd %xmm0, %xmm0, %xmm0    # sum the two doubles -> low 64 bits hold total

    /* ------------------------------------------------------------
     * Scalar cleanup loop for remainder (1-3 elements)
     * ------------------------------------------------------------ */
.Lscalar_loop:
    cmp     %rdx, %rsi             # compare k with row_end
    jle     .Lstore_result         # if k >= row_end, done

    mov     (%rcx, %rdx, 8), %rax  # col[k]
    vmovsd  (%r9, %rax, 8), %xmm1  # x[col[k]]
    vmovsd  (%r8, %rdx, 8), %xmm2  # val[k]
    vmulsd  %xmm2, %xmm1, %xmm1    # val * x
    vaddsd  %xmm1, %xmm0, %xmm0    # accumulate

    inc     %rdx                   # k++
    jmp     .Lscalar_loop

    /* ------------------------------------------------------------
     * Store result and advance to next row
     * ------------------------------------------------------------ */
.Lstore_result:
    vmovsd  %xmm0, (%r10)          # y[i] = sum
    add     $8, %r10               # advance y pointer

    dec     %rdi                   # nrows--
    jnz     .Louter_loop

.Lreturn:
    ret

.size spmv, .-spmv
