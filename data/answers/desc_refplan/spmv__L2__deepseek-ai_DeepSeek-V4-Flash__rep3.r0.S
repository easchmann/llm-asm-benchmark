.globl spmv

spmv:
    # Load y from stack into r10
    movq 8(%rsp), %r10

    # rdi = nrows (counter)
    # rdx = rowptr
    # r10 = y

.Lrow_loop:
    testq %rdi, %rdi
    jz   .Ldone

    # k = rowptr[i] (load from rdx)
    movq (%rdx), %rax
    # end = rowptr[i+1]
    movq 8(%rdx), %rsi

    # sum = 0.0
    xorpd %xmm0, %xmm0

    cmpq %rax, %rsi
    jle  .Lstore_row       # if end <= k, skip inner loop

.Linner_loop:
    # r11 = col[k]
    movq %rax, %r11
    shlq $3, %r11
    movq (%rcx,%r11), %r11

    # load val[k], multiply by x[col[k]]
    movsd (%r8,%rax,8), %xmm1
    mulsd (%r9,%r11,8), %xmm1
    addsd %xmm1, %xmm0

    incq %rax
    cmpq %rsi, %rax
    jl   .Linner_loop

.Lstore_row:
    movsd %xmm0, (%r10)

    # advance rowptr and y, decrement nrows
    addq $8, %rdx
    addq $8, %r10
    decq %rdi
    jmp  .Lrow_loop

.Ldone:
    ret
