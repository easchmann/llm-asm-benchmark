    .section .text
    .globl spmv
    .type spmv, @function

spmv:
    # Arguments:
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # y is at 8(%rsp) on entry

    # Load y pointer into r10
    movq 8(%rsp), %r10

    # Outer loop: iterate over rows
    # rdi = nrows (loop counter)
    # rdx = rowptr (advance by 8 each row)
    # r10 = y (advance by 8 each row)

row_loop:
    # Load rowptr[i] into rax (k start)
    movq (%rdx), %rax

    # Load rowptr[i+1] into rsi (k end)
    movq 8(%rdx), %rsi

    # Initialize sum to 0.0
    xorpd %xmm0, %xmm0

    # Inner loop: k from rax to rsi
    # Check if k < end
inner_loop:
    cmpq %rsi, %rax
    je inner_done

    # col_index = col[k]
    # col[k] is at col + 8*k
    lea (%rcx, %rax, 8), %r11
    movq (%r11), %r11

    # v = val[k]
    # val[k] is at val + 8*k
    lea (%r8, %rax, 8), %r12
    movsd (%r12), %xmm1

    # x_val = x[col_index]
    # x[col_index] is at x + 8*col_index
    lea (%r9, %r11, 8), %r13
    movsd (%r13), %xmm2

    # sum += v * x_val
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    # k++
    incq %rax
    jmp inner_loop

inner_done:
    # Store sum to y[i]
    movsd %xmm0, (%r10)

    # Advance pointers
    addq $8, %rdx      # rowptr += 8
    addq $8, %r10      # y += 8
    decq %rdi          # nrows--

    # Check if more rows
    jg row_loop

    ret

    .size spmv, .-spmv
