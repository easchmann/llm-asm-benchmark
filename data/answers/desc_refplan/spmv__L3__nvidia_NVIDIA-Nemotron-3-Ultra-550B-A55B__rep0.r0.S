.section .text
.globl spmv
.type spmv, @function
spmv:
    # rdi = nrows
    # rsi = ncols (unused)
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # 8(%rsp) = y

    mov 8(%rsp), %r10           # r10 = y (output vector)

    test %rdi, %rdi             # nrows == 0?
    jz .Ldone                   # (spec says nrows>=1, but safe)

.Louter_loop:
    mov (%rdx), %rax            # rax = rowptr[i] (start index k)
    mov 8(%rdx), %rsi           # rsi = rowptr[i+1] (end index)

    vxorpd %xmm0, %xmm0, %xmm0  # xmm0 = sum = 0.0

    cmp %rax, %rsi
    jle .Lstore_sum             # empty row (start >= end)

.Linner_loop:
    mov (%rcx,%rax,8), %r11     # r11 = col[k]
    vmovsd (%r8,%rax,8), %xmm1  # xmm1 = val[k]
    vmulsd (%r9,%r11,8), %xmm1, %xmm1  # xmm1 = val[k] * x[col[k]]
    vaddsd %xmm1, %xmm0, %xmm0  # sum += xmm1

    inc %rax                    # k++
    cmp %rax, %rsi
    jl .Linner_loop             # while k < end

.Lstore_sum:
    vmovsd %xmm0, (%r10)        # y[i] = sum

    add $8, %rdx                # rowptr++
    add $8, %r10                # y++
    dec %rdi                    # nrows--
    jnz .Louter_loop

.Ldone:
    ret
.size spmv, .-spmv
