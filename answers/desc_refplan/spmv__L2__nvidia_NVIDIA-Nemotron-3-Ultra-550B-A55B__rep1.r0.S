.section .text
.global spmv
.type spmv, @function
spmv:
    // Load 7th argument (y) from stack into r10
    mov 8(%rsp), %r10

    // rdi = nrows (loop counter)
    // rsi = ncols (unused, will be reused for row end)
    // rdx = rowptr (advances by 8 each row)
    // rcx = col (base)
    // r8  = val (base)
    // r9  = x (base)
    // r10 = y (advances by 8 each row)

    test %rdi, %rdi
    jz .Ldone

.Louter_loop:
    // k = rowptr[i]
    mov (%rdx), %rax
    // end = rowptr[i+1]
    mov 8(%rdx), %rsi

    // sum = 0.0
    xorpd %xmm0, %xmm0

    // if k >= end, skip inner loop (empty row)
    cmp %rsi, %rax
    jge .Lstore_sum

.Linner_loop:
    // r11 = col[k]
    mov (%rcx, %rax, 8), %r11
    // xmm1 = val[k]
    movsd (%r8, %rax, 8), %xmm1
    // xmm1 *= x[col[k]]
    mulsd (%r9, %r11, 8), %xmm1
    // sum += xmm1
    addsd %xmm1, %xmm0

    inc %rax
    cmp %rsi, %rax
    jl .Linner_loop

.Lstore_sum:
    // y[i] = sum
    movsd %xmm0, (%r10)

    // Advance to next row
    add $8, %rdx
    add $8, %r10

    dec %rdi
    jnz .Louter_loop

.Ldone:
    ret
