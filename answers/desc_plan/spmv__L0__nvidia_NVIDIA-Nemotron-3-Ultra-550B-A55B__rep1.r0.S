.section .text
.globl spmv
.type spmv, @function
spmv:
    /* Load 7th argument (y) from stack before modifying RSP */
    mov 8(%rsp), %r11          /* y = [RSP+8] */

    /* Save callee-saved registers */
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    /* Move arguments to callee-saved registers */
    mov %rdi, %r12             /* nrows */
    mov %rdx, %r13             /* rowptr */
    mov %rcx, %r14             /* col */
    mov %r8, %r15              /* val */
    mov %r9, %r10              /* x */

    /* Initialize row index i = 0 */
    xor %rbx, %rbx

.Louter_loop:
    cmp %r12, %rbx
    jge .Louter_done           /* if i >= nrows, exit */

    /* Load rowptr[i] and rowptr[i+1] */
    mov (%r13, %rbx, 8), %rax      /* row_start = rowptr[i] */
    mov 8(%r13, %rbx, 8), %rdx     /* row_end   = rowptr[i+1] */

    /* nnz = row_end - row_start */
    sub %rax, %rdx                 /* rdx = nnz */
    je .Lempty_row                 /* if nnz == 0 */

    /* Non-empty row: set up inner loop */
    mov %rax, %rsi                 /* rsi = k = row_start */
    mov %rdx, %r8                  /* r8  = nnz (save for remainder check) */
    shr $1, %rdx                   /* rdx = pair_count = nnz >> 1 */

    /* Zero accumulator (XMM0) */
    xorpd %xmm0, %xmm0

    /* Vectorized pair loop (2 doubles per iteration) */
    test %rdx, %rdx
    jz .Lremainder_check

.Lpair_loop:
    /* Load col[k] and col[k+1] */
    mov (%r14, %rsi, 8), %rax      /* col[k] */
    mov 8(%r14, %rsi, 8), %rcx     /* col[k+1] */

    /* Load x[col[k]] and x[col[k+1]] */
    movsd (%r10, %rax, 8), %xmm1   /* x[col[k]]   -> xmm1[63:0] */
    movsd (%r10, %rcx, 8), %xmm2   /* x[col[k+1]] -> xmm2[63:0] */

    /* Combine into xmm1 = [x[col[k]], x[col[k+1]]] */
    unpcklpd %xmm2, %xmm1

    /* Load val[k] and val[k+1] (unaligned, 16 bytes) */
    movupd (%r15, %rsi, 16), %xmm2

    /* Multiply and accumulate */
    mulpd %xmm2, %xmm1
    addpd %xmm1, %xmm0

    /* k += 2 */
    add $2, %rsi
    dec %rdx
    jnz .Lpair_loop

.Lremainder_check:
    /* Process last element if nnz is odd */
    test $1, %r8
    jz .Lhorizontal_add

    mov (%r14, %rsi, 8), %rax      /* col[k] */
    movsd (%r10, %rax, 8), %xmm1   /* x[col[k]] */
    movsd (%r15, %rsi, 8), %xmm2   /* val[k] */
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

.Lhorizontal_add:
    /* Horizontal add of the two partial sums in xmm0 */
    movhlps %xmm0, %xmm1           /* xmm1[63:0] = xmm0[127:64] */
    addsd %xmm1, %xmm0             /* xmm0[63:0] += xmm1[63:0] */

    /* Store result y[i] = sum */
    movsd %xmm0, (%r11, %rbx, 8)
    jmp .Lnext_row

.Lempty_row:
    /* Empty row: y[i] = 0 */
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r11, %rbx, 8)

.Lnext_row:
    inc %rbx
    jmp .Louter_loop

.Louter_done:
    /* Restore callee-saved registers and return */
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size spmv, .-spmv
