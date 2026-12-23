.section .text
.globl spmv
.type spmv, @function
spmv:
    # System V AMD64 calling convention:
    # rdi = nrows
    # rsi = ncols (unused)
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # 7th argument (y) is on stack at 8(%rsp)

    mov 8(%rsp), %r10           # r10 = y (output vector)

    test %rdi, %rdi             # if nrows == 0, nothing to do
    jz .Ldone

.Louter_loop:
    mov (%rdx), %rax            # rax = rowptr[i] (start index k)
    mov 8(%rdx), %rsi           # rsi = rowptr[i+1] (end index)

    xorpd %xmm0, %xmm0          # xmm0 = sum = 0.0

    cmp %rax, %rsi
    jge .Lstore_sum             # empty row (start >= end)

.Linner_loop:
    mov (%rcx,%rax,8), %r11     # r11 = col[k]
    movsd (%r8,%rax,8), %xmm1   # xmm1 = val[k]
    mulsd (%r9,%r11,8), %xmm1   # xmm1 *= x[col[k]]
    addsd %xmm1, %xmm0          # sum += xmm1

    inc %rax                    # k++
    cmp %rax, %rsi
    jl .Linner_loop             # while k < end

.Lstore_sum:
    movsd %xmm0, (%r10)         # y[i] = sum

    add $8, %rdx                # advance rowptr to next row
    add $8, %r10                # advance y to next element
    dec %rdi                    # decrement row counter
    jnz .Louter_loop

.Ldone:
    ret
.size spmv, .-spmv
