.globl spmv
.text
spmv:
    # Load y pointer from stack (7th arg)
    movq 8(%rsp), %r10

    # rdi = remaining rows, rdx = &rowptr[0], r10 = &y[0]
    # rsi is ncols, but unused

.Lrow_loop:
    testq %rdi, %rdi
    jz .Ldone

    # Load k = rowptr[i], end = rowptr[i+1]
    movq (%rdx), %rax          # k
    movq 8(%rdx), %rsi         # end

    xorpd %xmm0, %xmm0         # sum = 0.0

    cmpq %rsi, %rax
    jge .Lstore_row            # empty row, skip inner loop

.Linner_loop:
    # r11 = col[k]
    movq (%rcx, %rax, 8), %r11

    # load val[k] into xmm1
    movsd (%r8, %rax, 8), %xmm1

    # multiply by x[col[k]]
    mulsd (%r9, %r11, 8), %xmm1

    # add to sum
    addsd %xmm1, %xmm0

    incq %rax
    cmpq %rsi, %rax
    jl .Linner_loop

.Lstore_row:
    # store sum to y[i]
    movsd %xmm0, (%r10)

    # advance rowptr pointer, y pointer, decrement row count
    addq $8, %rdx
    addq $8, %r10
    decq %rdi
    jmp .Lrow_loop

.Ldone:
    ret
