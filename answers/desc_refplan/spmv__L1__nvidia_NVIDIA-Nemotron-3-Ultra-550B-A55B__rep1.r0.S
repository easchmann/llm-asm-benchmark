.text
.globl spmv
.type spmv, @function
spmv:
    mov 8(%rsp), %r10          # load y (7th argument)
    test %rdi, %rdi            # nrows == 0?
    jz .Lreturn                # (though nrows >= 1 per spec)

.Louter:
    mov (%rdx), %rax           # k = rowptr[i]
    mov 8(%rdx), %rsi          # end = rowptr[i+1]
    vxorpd %xmm0, %xmm0, %xmm0 # sum = 0.0
    cmp %rsi, %rax
    jge .Lstore                # empty row

.Linner:
    mov (%rcx,%rax,8), %r11    # r11 = col[k]
    vmovsd (%r8,%rax,8), %xmm1 # xmm1 = val[k]
    vmulsd (%r9,%r11,8), %xmm1, %xmm1 # xmm1 *= x[col[k]]
    vaddsd %xmm1, %xmm0, %xmm0 # sum += xmm1
    inc %rax                   # k++
    cmp %rsi, %rax
    jl .Linner                 # while k < end

.Lstore:
    vmovsd %xmm0, (%r10)       # y[i] = sum
    add $8, %rdx               # advance rowptr pointer
    add $8, %r10               # advance y pointer
    dec %rdi
    jnz .Louter

.Lreturn:
    ret
.size spmv, .-spmv
