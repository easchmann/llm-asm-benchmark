.text
.globl spmv
.type spmv,@function
spmv:
    # rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col, r8 = val, r9 = x
    # 7th argument (y) is on the stack at entry: 8(%rsp)
    push %r12
    push %r13
    movq 24(%rsp), %r10        # y pointer (offset shifted by the two pushes)

    xorq %rax, %rax            # i = 0

.Lrowloop:
    cmpq %rdi, %rax
    jge .Ldone

    movq (%rdx,%rax,8), %r11   # start = rowptr[i]
    movq 8(%rdx,%rax,8), %r12  # end   = rowptr[i+1]

    vxorpd %xmm0, %xmm0, %xmm0 # sum = 0.0

.Lnzloop:
    cmpq %r12, %r11
    jge .Lstorerow

    movq (%rcx,%r11,8), %r13      # colidx = col[j]
    movsd (%r8,%r11,8), %xmm1     # val[j]
    movsd (%r9,%r13,8), %xmm2     # x[colidx]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %r11
    jmp .Lnzloop

.Lstorerow:
    movsd %xmm0, (%r10,%rax,8)    # y[i] = sum
    incq %rax
    jmp .Lrowloop

.Ldone:
    pop %r13
    pop %r12
    ret

.size spmv, .-spmv
