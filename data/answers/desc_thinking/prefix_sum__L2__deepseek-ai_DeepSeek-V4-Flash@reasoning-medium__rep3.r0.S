    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    test %rdi, %rdi
    jle .L_done                 # if n <= 0, return

    xor %eax, %eax              # total = 0 (zero extends to rax)
    xor %r8d, %r8d              # i = 0

    # Precompute n-1 in r9 for bound checks
    mov %rdi, %r9
    sub $1, %r9                 # r9 = n-1

    # if i >= n-1, no pair exists -> go to scalar loop
    cmp %r8, %r9
    jle .L_scalar_loop

.L_pair_loop:
    # Load two elements a[i], a[i+1] into xmm0 (128-bit unaligned)
    movdqu (%rsi, %r8, 8), %xmm0

    # Compute local prefix: xmm1 = xmm0 >> 8 bytes (zero in low lane)
    psrldq $8, %xmm0, %xmm1     # xmm1 = [0, a[i]]
    paddq %xmm1, %xmm0          # xmm0 = [a[i], a[i]+a[i+1]]

    # Broadcast total from scalar register rax into both lanes of xmm2
    movq %rax, %xmm2
    punpcklqdq %xmm2, %xmm2     # xmm2 = [total, total]

    # Add previous total to both lanes
    paddq %xmm2, %xmm0          # xmm0 = [total+a[i], total+a[i]+a[i+1]]

    # Store the two output values
    movdqu %xmm0, (%rdx, %r8, 8)

    # Update total = high lane of xmm0 (i.e., total+a[i]+a[i+1])
    movhlps %xmm0, %xmm1        # xmm1 = high lane of xmm0 in low lane
    movq %xmm1, %rax

    # i += 2
    add $2, %r8

    # Continue while i < n-1
    cmp %r8, %r9
    jg .L_pair_loop

.L_scalar_loop:
    # Handle any remaining element(s)
    cmp %rdi, %r8
    jge .L_done

    movq (%rsi, %r8, 8), %r9    # load a[i]
    addq %r9, %rax              # total += a[i]
    movq %rax, (%rdx, %r8, 8)   # out[i] = total
    incq %r8                    # i++
    jmp .L_scalar_loop

.L_done:
    ret
    .size prefix_sum, .-prefix_sum
