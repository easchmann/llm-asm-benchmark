.text
.globl spmv
.type spmv, @function

spmv:
    # Arguments (System V ABI):
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # 8(%rsp) = y

    # Load y into r10 (r10 is a general-purpose register, but we need to be careful)
    # Actually, r10 is caller-saved, so it's fine. But we used r12, r13 which are callee-saved.
    # Let's fix by using caller-saved registers only or saving r12, r13.
    # Better: use r14 and r15 which are also caller-saved? No, r14, r15 are callee-saved.
    # Caller-saved: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11
    # Callee-saved: r12, r13, r14, r15, rbp, rsp
    # So we should use r10, r11 for temporaries, and avoid r12-r15.

    movq 8(%rsp), %r10       # r10 = y

row_loop:
    testq %rdi, %rdi
    jle   done

    # k = rowptr[i] (index)
    movq (%rdx), %rax        # rax = k = rowptr[i]
    # end = rowptr[i+1] (index)
    movq 8(%rdx), %rsi       # rsi = end = rowptr[i+1]

    # sum = 0.0
    xorpd %xmm0, %xmm0

inner_loop:
    cmpq %rsi, %rax
    jge   store_y

    # col_k = col[k]  where col is array of long (8 bytes each)
    leaq (%rcx,%rax,8), %r11   # r11 = &col[k]
    movq (%r11), %r11          # r11 = col[k] (index into x)

    # v = val[k]  where val is array of double (8 bytes each)
    # Use r10? No, r10 is y. Use r8? No, r8 is val base. 
    # Let's use stack or another caller-saved reg. r10 is used for y.
    # We can use r10 temporarily? No, we need it for storing y.
    # Let's use r10 for y, and use another register for the val pointer.
    # Actually, we can compute &val[k] and use it directly without storing in a reg.
    
    # v = val[k]
    movsd 8(%r8,%rax,8), %xmm1        # xmm1 = val[k]

    # xk = x[col_k]
    movsd 8(%r9,%r11,8), %xmm2        # xmm2 = x[col_k]

    # product = v * xk
    mulsd %xmm2, %xmm1

    # sum += product
    addsd %xmm1, %xmm0

    # k++
    incq %rax
    jmp inner_loop

store_y:
    # y[i] = sum
    movsd %xmm0, (%r10)

    # Advance rowptr pointer by 8 bytes (one long)
    addq $8, %rdx
    # Advance y pointer by 8 bytes (one double)
    addq $8, %r10

    decq %rdi
    jmp row_loop

done:
    ret

.size spmv, .-spmv
