.globl spmv
.type spmv, @function
spmv:
    # Load the 7th argument (y) from the stack
    mov 8(%rsp), %r10          # r10 = y (output array)

    # Move nrows to a counter register
    mov %rdi, %r11             # r11 = nrows (loop counter)

    # Use rdi as pointer to current rowptr[i] (initially rowptr base)
    mov %rdx, %rdi             # rdi = rowptr

    # rcx = col (base), r8 = val (base), r9 = x (base) already in registers

.Louter_loop:
    # Load rowptr[i] and rowptr[i+1]
    mov (%rdi), %rax           # rax = rowptr[i] (start index)
    mov 8(%rdi), %rdx          # rdx = rowptr[i+1] (end index)
    add $8, %rdi               # advance rowptr pointer for next row

    # Initialize inner loop
    mov %rax, %rsi             # rsi = k = start index
    xorpd %xmm0, %xmm0         # xmm0 = sum = 0.0

.Linner_loop:
    cmp %rsi, %rdx             # compare k with end
    jle .Linner_done           # if k >= end, exit inner loop

    # Load column index col[k]
    mov (%rcx, %rsi, 8), %rax  # rax = col[k]
    # Load val[k]
    movsd (%r8, %rsi, 8), %xmm1
    # Load x[col[k]]
    movsd (%r9, %rax, 8), %xmm2
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    inc %rsi                   # k++
    jmp .Linner_loop

.Linner_done:
    # Store result y[i] = sum
    movsd %xmm0, (%r10)
    add $8, %r10               # advance y pointer

    dec %r11                   # decrement row counter
    jnz .Louter_loop           # loop if rows remain

    ret
.size spmv, .-spmv
