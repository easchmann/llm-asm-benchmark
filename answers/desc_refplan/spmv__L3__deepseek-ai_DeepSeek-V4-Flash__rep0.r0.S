    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Load y (7th argument) from stack into r10
    movq    8(%rsp), %r10

    # rdi = nrows (remaining rows)
    # rdx = rowptr (advanced by 8 per row)
    # r10 = y (advanced by 8 per row)
    # rax = k (current nonzero index)
    # rsi = end (rowptr[i+1])
    # r11 = col[k] temporary
    # xmm0 = row sum, xmm1 = temp

    # Initialize: process rows until rdi == 0
    testq   %rdi, %rdi
    jz      .Ldone

.Lrow_loop:
    # k = rowptr[i]
    movq    (%rdx), %rax
    # end = rowptr[i+1]
    movq    8(%rdx), %rsi

    # sum = 0.0
    xorpd   %xmm0, %xmm0

    # Check empty row: if k >= end, skip inner loop
    cmpq    %rsi, %rax
    jge     .Lstore

.Linner_loop:
    # r11 = col[k]
    movq    (%rcx,%rax,8), %r11
    # temp = val[k] * x[col[k]]
    movsd   (%r9,%r11,8), %xmm1
    mulsd   (%r8,%rax,8), %xmm1
    # sum += temp
    addsd   %xmm1, %xmm0
    # k++
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Linner_loop

.Lstore:
    # y[i] = sum
    movsd   %xmm0, (%r10)
    # advance rowptr pointer
    addq    $8, %rdx
    # advance y pointer
    addq    $8, %r10
    # decrement row count
    decq    %rdi
    jnz     .Lrow_loop

.Ldone:
    ret
    .size spmv, .-spmv
