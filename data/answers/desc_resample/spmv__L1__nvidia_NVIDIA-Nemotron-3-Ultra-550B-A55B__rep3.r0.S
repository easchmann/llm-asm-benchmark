/* Sparse matrix-vector multiplication (CSR format) using AVX2.
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 */
.section .text
.globl spmv
.type spmv, @function
spmv:
    /* Save callee-saved register r12 (used for y_base) */
    pushq   %r12

    /* Arguments (System V AMD64 ABI):
     *   rdi = nrows
     *   rsi = ncols (unused)
     *   rdx = rowptr
     *   rcx = col
     *   r8  = val
     *   r9  = x
     *   [rsp+8] = y (7th argument on stack)
     * After push %r12, y is at 16(%rsp).
     */
    movq    16(%rsp), %r12      # y_base
    movq    %rdi, %r10          # nrows
    xorq    %r11, %r11          # i = 0 (row index)

    /* Registers preserved across row loop:
     *   r10 = nrows
     *   r11 = i
     *   r12 = y_base
     *   rdx = rowptr
     *   rcx = col
     *   r8  = val
     *   r9  = x
     */

.row_loop:
    cmpq    %r10, %r11
    jge     .done

    /* Load rowptr[i] and rowptr[i+1] */
    movq    (%rdx, %r11, 8), %rax       # start = rowptr[i]
    movq    8(%rdx, %r11, 8), %rsi      # end   = rowptr[i+1]
    subq    %rax, %rsi                  # rsi = count (nonzeros in row)
    jz      .zero_row

    vxorpd  %ymm0, %ymm0, %ymm0         # vector accumulator = 0

    cmpq    $4, %rsi
    jl      .scalar_loop

.vec_loop:
    /* Set gather mask (all ones) */
    vpcmpeqd %ymm1, %ymm1, %ymm1

    /* Load 4 column indices (64-bit each) */
    vmovdqu (%rcx, %rax, 8), %ymm3

    /* Gather 4 x values: x[col[k]] */
    vpgatherqd (%r9, %ymm3, 8), %ymm1

    /* Load 4 val elements */
    vmovdqu (%r8, %rax, 8), %ymm2

    /* Multiply and accumulate */
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rax
    subq    $4, %rsi
    cmpq    $4, %rsi
    jge     .vec_loop

    /* Horizontal sum of ymm0 (4 doubles) */
    subq    $32, %rsp
    vmovdqu %ymm0, (%rsp)
    movsd   (%rsp), %xmm1
    addsd   8(%rsp), %xmm1
    addsd   16(%rsp), %xmm1
    addsd   24(%rsp), %xmm1
    addq    $32, %rsp

.scalar_loop:
    testq   %rsi, %rsi
    jz      .store_result

.scalar_loop_top:
    movq    (%rcx, %rax, 8), %rdi       # column index
    movsd   (%r9, %rdi, 8), %xmm2       # x[col]
    mulsd   (%r8, %rax, 8), %xmm2       # val
    addsd   %xmm2, %xmm1
    incq    %rax
    decq    %rsi
    jnz     .scalar_loop_top

.store_result:
    movsd   %xmm1, (%r12, %r11, 8)      # y[i] = sum
    jmp     .next_row

.zero_row:
    xorpd   %xmm1, %xmm1
    movsd   %xmm1, (%r12, %r11, 8)      # y[i] = 0

.next_row:
    incq    %r11
    jmp     .row_loop

.done:
    popq    %r12
    ret

.size spmv, .-spmv
