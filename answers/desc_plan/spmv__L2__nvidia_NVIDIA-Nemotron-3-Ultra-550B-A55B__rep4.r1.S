/* spmv.s - Sparse matrix-vector multiplication (CSR format) */
#include <asm/unistd.h>

    .text
    .globl  spmv
    .type   spmv, @function
    .align  16

spmv:
    /* ------------------------------------------------------------
     * Prologue: save callee-saved registers and align stack to 16 bytes
     * ------------------------------------------------------------ */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp                /* 5*8 + 8 = 48 bytes, 16-byte aligned */

    /* ------------------------------------------------------------
     * Argument register map (System V AMD64 ABI):
     *   rdi = nrows
     *   rsi = ncols  (unused)
     *   rdx = rowptr
     *   rcx = col
     *   r8  = val
     *   r9  = x
     *   [rsp+56] = y   (7th argument, after 5 pushes + 8 alignment)
     * ------------------------------------------------------------ */
    movq    56(%rsp), %r10          /* r10 = y (base address) */

    /* ------------------------------------------------------------
     * Register usage in the loops:
     *   rbx  = row index i (0 .. nrows-1)
     *   r11  = row_start  (rowptr[i])
     *   r12  = row_end    (rowptr[i+1])
     *   r13  = pointer into col array  (col + row_start*8)
     *   r14  = pointer into val array  (val + row_start*8)
     *   r15  = remaining element count in current row
     *   xmm0 = accumulator 0
     *   xmm1 = accumulator 1
     * ------------------------------------------------------------ */

    xorq    %rbx, %rbx              /* i = 0 */

.outer_loop:
    cmpq    %rdi, %rbx              /* compare i with nrows */
    jge     .done

    /* row_start = rowptr[i] */
    movq    (%rdx,%rbx,8), %r11
    /* row_end   = rowptr[i+1] */
    movq    8(%rdx,%rbx,8), %r12

    /* len = row_end - row_start */
    movq    %r12, %r15
    subq    %r11, %r15
    testq   %r15, %r15
    jz      .empty_row

    /* Set up pointers for this row */
    leaq    (%rcx,%r11,8), %r13     /* col + row_start*8 */
    leaq    (%r8,%r11,8),  %r14     /* val + row_start*8 */

    /* Zero accumulators */
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1

.inner_loop:
    cmpq    $2, %r15
    jl      .remainder

    /* ---- Process two elements ---- */
    /* Load column indices */
    movq    (%r13), %rax
    movq    8(%r13), %rcx           /* use rcx (caller-saved) to preserve rowptr in rdx */

    /* Load matrix values */
    movsd   (%r14), %xmm2
    movsd   8(%r14), %xmm3

    /* Load x vector elements */
    movsd   (%r9,%rax,8), %xmm4
    movsd   (%r9,%rcx,8), %xmm5

    /* Multiply and accumulate */
    mulsd   %xmm2, %xmm4
    mulsd   %xmm3, %xmm5
    addsd   %xmm4, %xmm0
    addsd   %xmm5, %xmm1

    /* Advance pointers and decrement count */
    addq    $16, %r13
    addq    $16, %r14
    subq    $2, %r15
    jmp     .inner_loop

.remainder:
    testq   %r15, %r15
    jz      .store_result

    /* ---- Process last element (r15 == 1) ---- */
    movq    (%r13), %rax
    movsd   (%r14), %xmm2
    movsd   (%r9,%rax,8), %xmm4
    mulsd   %xmm2, %xmm4
    addsd   %xmm4, %xmm0

.store_result:
    /* Combine accumulators and store */
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r10,%rbx,8)
    jmp     .next_row

.empty_row:
    /* Store 0.0 for empty row */
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r10,%rbx,8)

.next_row:
    incq    %rbx
    jmp     .outer_loop

.done:
    /* ------------------------------------------------------------
     * Epilogue: restore registers and return
     * ------------------------------------------------------------ */
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   spmv, .-spmv
