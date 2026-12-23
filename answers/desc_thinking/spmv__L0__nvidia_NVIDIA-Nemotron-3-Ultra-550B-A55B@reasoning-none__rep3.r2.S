.section .text
.align 16
.globl spmv
.type spmv, @function
spmv:
    # System V AMD64 ABI:
    # rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col, r8 = val, r9 = x
    # y is on stack at 8(%rsp)

    # Save callee-saved registers that we modify: r12, r13, r14, rbx
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    movq 40(%rsp), %r10         # r10 = y (8(%rsp) was return addr, +32 for 4 pushes = 40)
    xorl %eax, %eax             # i = 0 (row index)
    testq %rdi, %rdi            # if (nrows == 0) return
    jle .Lend

.Louter:
    # Load rowptr[i] and rowptr[i+1]
    movq (%rdx,%rax,8), %r11    # r11 = rowptr[i] (start index k)
    movq 8(%rdx,%rax,8), %r12   # r12 = rowptr[i+1] (end index k)

    vxorpd %xmm0, %xmm0, %xmm0  # scalar accumulator = 0.0

    cmpq %r11, %r12             # if start >= end, row is empty
    jle .Lstore_row

    # rsi = &val[start]
    leaq (%r8,%r11,8), %rsi

    # Process elements in chunks of 4
    movq %r12, %r13             # r13 = end
    subq %r11, %r13             # r13 = count
    andq $-4, %r13              # r13 = count rounded down to multiple of 4
    jz .Lscalar_tail            # if less than 4 elements, jump to tail

    # r13 = number of elements to process in vectorized loop (multiple of 4)
    # r11 = current k
    # rsi = current val pointer
.Lvec_loop:
    # Element 0
    movq (%rcx,%r11,8), %r14
    vmovsd (%rsi), %xmm1
    vmulsd (%r9,%r14,8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    # Element 1
    movq 8(%rcx,%r11,8), %r14
    vmovsd 8(%rsi), %xmm1
    vmulsd (%r9,%r14,8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    # Element 2
    movq 16(%rcx,%r11,8), %r14
    vmovsd 16(%rsi), %xmm1
    vmulsd (%r9,%r14,8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    # Element 3
    movq 24(%rcx,%r11,8), %r14
    vmovsd 24(%rsi), %xmm1
    vmulsd (%r9,%r14,8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    addq $4, %r11
    addq $32, %rsi
    subq $4, %r13
    jnz .Lvec_loop

.Lscalar_tail:
    # Process remaining 0-3 elements
    movq %r12, %r13
    subq %r11, %r13             # r13 = remaining count
    jz .Lstore_row

.Lscalar_loop:
    movq (%rcx,%r11,8), %r14
    vmovsd (%rsi), %xmm1
    vmulsd (%r9,%r14,8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    addq $1, %r11
    addq $8, %rsi
    decq %r13
    jnz .Lscalar_loop

.Lstore_row:
    vmovsd %xmm0, (%r10,%rax,8) # y[i] = sum
    incq %rax                   # i++
    cmpq %rdi, %rax
    jl .Louter

.Lend:
    vzeroupper
    # Restore callee-saved registers in reverse order
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size spmv, .-spmv
