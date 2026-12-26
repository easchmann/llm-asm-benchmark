.section .text
.global spmv
.type spmv, @function
spmv:
    /* Save callee-saved register r12 (used for column index temporary) */
    pushq   %r12

    /* Load 7th argument (y) from stack */
    movq    8(%rsp), %r10       # y = *(rsp+8) before push; after push it's at 16(%rsp) but we load before push? 
    /* Actually at function entry: rsp points to return address. 7th arg is at 8(%rsp). 
       We load it now before pushing r12. */
    movq    8(%rsp), %r10       # y

    /* Initialize row index and row counter */
    xorl    %esi, %esi          # row index i = 0 (rsi is caller-saved, originally ncols, unused)
    /* rdi = nrows (caller-saved), we'll decrement it */

.row_loop:
    /* Load rowptr[i] and rowptr[i+1] */
    movq    (%rdx,%rsi,8), %rax     # rax = rowptr[i] (start index)
    movq    8(%rdx,%rsi,8), %r11    # r11 = rowptr[i+1]
    subq    %rax, %r11              # r11 = length (number of nonzeros in row i)
    jz      .empty_row              # if length == 0, skip inner loop

    xorpd   %xmm0, %xmm0            # sum = 0.0

.inner_loop:
    /* Process 4 nonzeros per iteration */
    cmpq    $4, %r11
    jl      .inner_tail

    /* Nonzero 0 */
    movq    (%rcx,%rax,8), %r12         # r12 = col[j]
    movsd   (%r8,%rax,8), %xmm1         # xmm1 = val[j]
    movsd   (%r9,%r12,8), %xmm2         # xmm2 = x[col[j]]
    mulsd   %xmm2, %xmm1                # xmm1 = val[j] * x[col[j]]
    addsd   %xmm1, %xmm0                # sum += ...

    /* Nonzero 1 */
    movq    8(%rcx,%rax,8), %r12
    movsd   8(%r8,%rax,8), %xmm1
    movsd   (%r9,%r12,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    /* Nonzero 2 */
    movq    16(%rcx,%rax,8), %r12
    movsd   16(%r8,%rax,8), %xmm1
    movsd   (%r9,%r12,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    /* Nonzero 3 */
    movq    24(%rcx,%rax,8), %r12
    movsd   24(%r8,%rax,8), %xmm1
    movsd   (%r9,%r12,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    addq    $4, %rax
    subq    $4, %r11
    jmp     .inner_loop

.inner_tail:
    /* Process remaining 0-3 nonzeros */
    testq   %r11, %r11
    jz      .store

    movq    (%rcx,%rax,8), %r12
    movsd   (%r8,%rax,8), %xmm1
    movsd   (%r9,%r12,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    addq    $1, %rax
    subq    $1, %r11
    jmp     .inner_tail

.store:
    movsd   %xmm0, (%r10,%rsi,8)        # y[i] = sum

.empty_row:
    incq    %rsi                        # i++
    decq    %rdi                        # nrows--
    jnz     .row_loop

    /* Restore callee-saved register and return */
    popq    %r12
    ret

.size spmv, .-spmv
