.section .text
.globl spmv
.type spmv, @function
spmv:
    # Load 7th argument (y) from stack: 8(%rsp) holds y
    mov 8(%rsp), %r10

    # Registers on entry (System V AMD64 ABI):
    # rdi = nrows, rsi = ncols (unused), rdx = rowptr
    # rcx = col, r8 = val, r9 = x, r10 = y
    # rdi will be row counter, rdx advances through rowptr, r10 advances through y

    test %rdi, %rdi
    jz .Lend

.Louter:
    # k = rowptr[i]
    mov (%rdx), %rax
    # end = rowptr[i+1]
    mov 8(%rdx), %rsi
    # sum = 0.0
    vxorpd %xmm0, %xmm0, %xmm0

    cmp %rax, %rsi
    je .Lstore

.Linner:
    # r11 = col[k]
    mov (%rcx, %rax, 8), %r11
    # xmm1 = val[k]
    vmovsd (%r8, %rax, 8), %xmm1
    # xmm1 *= x[col[k]]
    vmulsd (%r9, %r11, 8), %xmm1, %xmm1
    # sum += xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    inc %rax
    cmp %rax, %rsi
    jne .Linner

.Lstore:
    # y[i] = sum
    vmovsd %xmm0, (%r10)

    # Advance to next row
    add $8, %rdx
    add $8, %r10
    dec %rdi
    jnz .Louter

.Lend:
    ret

.size spmv, .-spmv
