    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Arguments (System V AMD64 ABI):
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # [rsp+8] = y

    # Load y from stack
    movq 8(%rsp), %r10

    # Setup:
    # rdi = nrows (loop counter)
    # rdx = rowptr (will advance)
    # r10 = y (will advance)
    # We'll use:
    #   rax = k (current nonzero index)
    #   rsi = end (rowptr[i+1])
    #   r11 = col index
    #   xmm0 = accumulator (sum)
    #   xmm1 = temporary

    # We need to be careful with register usage. Let's re-plan:
    # Use r12 for nrows counter (caller-saved is fine, we're the function)
    # Actually, let me just use available caller-saved registers.

    # rdi: nrows counter
    # rdx: rowptr pointer (current row's start)
    # r10: y pointer
    # rcx: col base pointer
    # r8: val base pointer
    # r9: x base pointer

    # Inner loop registers:
    # rax: k
    # r11: col[k]
    # xmm0: sum
    # xmm1: temp for x[col[k]]

.Lrow_loop:
    testq %rdi, %rdi
    jle .Ldone

    # Load rowptr[i] into rax (k = start)
    movq (%rdx), %rax

    # Load rowptr[i+1] into rsi (end)
    movq 8(%rdx), %rsi

    # Initialize sum to 0
    xorpd %xmm0, %xmm0

    # Inner loop: while k < end
.Linner_loop:
    cmpq %rsi, %rax
    jge .Lstore_y

    # col[k] = col[k*8 bytes] = [rcx + 8*rax]
    movq (%rcx, %rax, 8), %r11

    # x[col[k]] = x[r11] = [r9 + 8*r11]
    movsd (%r9, %r11, 8), %xmm1

    # val[k] = [r8 + 8*rax]
    # sum += val[k] * x[col[k]]
    movsd (%r8, %rax, 8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    # k++
    incq %rax
    jmp .Linner_loop

.Lstore_y:
    # Store sum to y[i]
    movsd %xmm0, (%r10)

    # Advance pointers
    addq $8, %rdx      # rowptr += 8
    addq $8, %r10      # y += 8
    decq %rdi          # nrows--

    jmp .Lrow_loop

.Ldone:
    ret

    .size spmv, .-spmv
