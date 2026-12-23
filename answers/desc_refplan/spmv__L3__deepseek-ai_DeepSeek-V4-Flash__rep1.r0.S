    .text
    .globl spmv
spmv:
    # Load y from stack (7th argument)
    movq    8(%rsp), %r10

    # rdi = remaining rows, rdx = rowptr pointer, r10 = y pointer
.Lrow_loop:
    testq   %rdi, %rdi
    jz      .Ldone

    # k = rowptr[i], end = rowptr[i+1]
    movq    (%rdx), %rax
    movq    8(%rdx), %rsi

    # sum = 0.0
    xorpd   %xmm0, %xmm0

    # Check if empty row
    cmpq    %rsi, %rax
    jge     .Lstore

.Lcol_loop:
    # r11 = col[k]
    movq    (%rcx,%rax,8), %r11
    # load val[k]
    movsd   (%r8,%rax,8), %xmm1
    # multiply by x[col[k]]
    mulsd   (%r9,%r11,8), %xmm1
    # add to sum
    addsd   %xmm1, %xmm0

    # k++
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lcol_loop

.Lstore:
    # y[i] = sum
    movsd   %xmm0, (%r10)

    # advance pointers and counters
    addq    $8, %rdx
    addq    $8, %r10
    decq    %rdi
    jmp     .Lrow_loop

.Ldone:
    ret
