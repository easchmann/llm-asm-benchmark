.section .text
.globl spmv
.type spmv, @function
spmv:
    # Load 7th argument (y) from stack
    mov 8(%rsp), %r10

    # rdi = nrows (loop counter)
    # rdx = rowptr (advances by 8 per row)
    # rcx = col (base)
    # r8  = val (base)
    # r9  = x (base)
    # r10 = y (advances by 8 per row)

    test %rdi, %rdi
    jz .Lend

.Louter:
    # Initialize accumulator to 0.0
    vxorpd %xmm0, %xmm0, %xmm0

    # Load rowptr[i] and rowptr[i+1]
    mov (%rdx), %rax          # k = rowptr[i]
    mov 8(%rdx), %rsi         # end = rowptr[i+1]

    cmp %rax, %rsi
    je .Lstore                # empty row

.Linner:
    # Load column index
    mov (%rcx,%rax,8), %r11
    # Load matrix value
    vmovsd (%r8,%rax,8), %xmm1
    # Load x[col[k]]
    vmovsd (%r9,%r11,8), %xmm2
    # Multiply val * x
    vmulsd %xmm2, %xmm1, %xmm1
    # Accumulate
    vaddsd %xmm1, %xmm0, %xmm0

    inc %rax
    cmp %rax, %rsi
    jne .Linner

.Lstore:
    # Store result y[i]
    vmovsd %xmm0, (%r10)

    # Advance to next row
    add $8, %rdx
    add $8, %r10
    dec %rdi
    jnz .Louter

.Lend:
    ret
.size spmv, .-spmv
