.section .text
.global spmv
.type spmv, @function
spmv:
    # Load 7th argument (y) from stack
    mov 8(%rsp), %r10

    # rdi = nrows (remaining rows), rdx = rowptr, r10 = y
    test %rdi, %rdi
    jz .Lreturn

.Lrow_loop:
    # rdx points to rowptr[i]
    mov (%rdx), %rax          # k = rowptr[i]
    mov 8(%rdx), %rsi         # end = rowptr[i+1] (reuse rsi, ncols not needed)

    xorpd %xmm0, %xmm0        # sum = 0.0

    cmp %rax, %rsi
    je .Lstore_sum            # empty row

.Linner_loop:
    # r11 = col[k]
    mov (%rcx, %rax, 8), %r11

    # xmm1 = val[k] * x[col[k]]
    movsd (%r8, %rax, 8), %xmm1
    mulsd (%r9, %r11, 8), %xmm1

    # sum += xmm1
    addsd %xmm1, %xmm0

    inc %rax                  # k++
    cmp %rax, %rsi
    jne .Linner_loop

.Lstore_sum:
    movsd %xmm0, (%r10)       # y[i] = sum

    add $8, %rdx              # advance rowptr
    add $8, %r10              # advance y
    dec %rdi                  # rows--
    jnz .Lrow_loop

.Lreturn:
    ret
.size spmv, .-spmv
