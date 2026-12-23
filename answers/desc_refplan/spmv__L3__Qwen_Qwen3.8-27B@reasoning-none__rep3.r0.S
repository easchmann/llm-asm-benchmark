    .globl spmv
    .type spmv, @function

spmv:
    # Arguments on entry:
    #   rdi = nrows
    #   rsi = ncols
    #   rdx = rowptr
    #   rcx = col
    #   r8  = val
    #   r9  = x
    #   8(%rsp) = y

    mov 8(%rsp), %r10      # r10 = y
    xor %xmm0, %xmm0       # sum = 0.0 (reuse for each row)
    # rdi will be used as loop counter for rows

.sp_row_loop:
    test %rdi, %rdi
    jle .sp_done

    # Load rowptr[i] and rowptr[i+1]
    mov (%rdx), %rax        # rax = rowptr[i] = start
    mov 8(%rdx), %rsi       # rsi = rowptr[i+1] = end

    # Reset sum
    xorpd %xmm0, %xmm0

    # Inner loop: accumulate sum
.sp_inner_loop:
    cmp %rax, %rsi
    je .sp_inner_done

    # col[k] is at col + 8*rax
    mov (%rcx,%rax,8), %r11  # r11 = col[k]

    # val[k] is at val + 8*rax
    movsd (%r8,%rax,8), %xmm1  # xmm1 = val[k]

    # x[col[k]] is at x + 8*r11
    movsd (%r9,%r11,8), %xmm2  # xmm2 = x[col[k]]

    # sum += val[k] * x[col[k]]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    inc %rax
    jmp .sp_inner_loop

.sp_inner_done:
    # Store sum to y[i]
    movsd %xmm0, (%r10)

    # Advance pointers
    add $8, %rdx       # rowptr[i+1]
    add $8, %r10       # y[i+1]
    dec %rdi

    jmp .sp_row_loop

.sp_done:
    ret

    .size spmv, .-spmv
