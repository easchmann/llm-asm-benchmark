.section .text
.globl spmv
.type spmv, @function
spmv:
    # Load the 7th argument (y) from the stack
    mov 8(%rsp), %r10          # y pointer

    # rdi = nrows (row counter)
    test %rdi, %rdi
    jz .Lend

    mov %rdx, %r11             # r11 = rowptr (current rowptr pointer)

.Lrow_loop:
    # Load row_start = rowptr[i], row_end = rowptr[i+1]
    mov (%r11), %rax           # row_start (also used as inner loop index)
    mov 8(%r11), %rsi          # row_end
    add $8, %r11               # advance rowptr pointer for next row

    xorpd %xmm0, %xmm0         # sum = 0.0

    cmp %rax, %rsi
    je .Lstore                 # empty row

    .p2align 4
.Linner_loop:
    # col_idx = col[j]
    mov (%rcx,%rax,8), %rdx
    # val_j = val[j]
    movsd (%r8,%rax,8), %xmm1
    # x_val = x[col_idx]
    movsd (%r9,%rdx,8), %xmm2
    # multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    inc %rax
    cmp %rax, %rsi
    jne .Linner_loop

.Lstore:
    movsd %xmm0, (%r10)        # y[i] = sum
    add $8, %r10               # advance y pointer

    dec %rdi                   # decrement row counter
    jnz .Lrow_loop

.Lend:
    ret

.size spmv, .-spmv
