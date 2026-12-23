.globl atax
.type atax, @function

.text
atax:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    pushq %rbp
    movq %rsp, %rbp

    # Save registers we'll use (callee-saved)
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Zero y[0..n-1] in chunks of 4 using SSE2 (works even if n not multiple of 4, handle remainder)
    xorl %eax, %eax
    movq %r8, %r10            # r10 = y pointer
    xorps %xmm0, %xmm0
    # Loop to zero n elements: vector part
    movq %rsi, %r11
    shrq $2, %r11             # r11 = n / 4
    jz .Lzero_rem             # skip if n<4
.Lzero_vec:
    movups %xmm0, (%r10)
    addq $16, %r10
    decq %r11
    jnz .Lzero_vec
.Lzero_rem:
    movq %rsi, %r11
    andq $3, %r11             # remainder r11 = n % 4
    jz .Lzero_done
.Lzero_single:
    movsd %xmm0, (%r10)
    addq $8, %r10
    decq %r11
    jnz .Lzero_single
.Lzero_done:

    # Outer loop over rows i = 0 .. m-1
    xorl %r12d, %r12d         # i = 0
.Lrow_loop:
    cmpq %rdi, %r12
    jge .Lend

    # Compute tmp[i] = sum_j A[i][j] * x[j]
    # For this row, start sum = 0
    xorps %xmm0, %xmm0        # zero accumulator (actually we can accumulate in xmm0)
    movq %rdx, %r10           # r10 = A + i*n
    imulq %rsi, %r12
    imulq $8, %r12
    addq %rdx, %r10           # r10 = A[i][0]

    # j loop
    xorl %r13d, %r13d         # j = 0
.Lcol_sum:
    cmpq %rsi, %r13
    jge .Lsum_done
    movsd (%r10), %xmm1       # load A[i][j]
    movsd (%rcx,%r13,8), %xmm2 # load x[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %r10
    incq %r13
    jmp .Lcol_sum
.Lsum_done:
    # store tmp[i]
    movsd %xmm0, (%r9,%r12,1)   # tmp[i] (r12 was scaled by 8 earlier so this works)

    # Now second loop: y[j] += A[i][j] * tmp[i]
    # Compute tmp[i] again from memory to avoid any dependency (or keep in xmm3)
    movsd (%r9,%r12,1), %xmm3   # tmp[i]

    # Reset row pointer and j loop
    movq %rdx, %r10
    imulq %rsi, %r12
    imulq $8, %r12
    addq %rdx, %r10             # r10 = A[i][0] again

    xorl %r13d, %r13d           # j = 0
.Lcol_y:
    cmpq %rsi, %r13
    jge .Lrow_done
    movsd (%r10), %xmm4         # A[i][j]
    mulsd %xmm3, %xmm4
    movsd (%r8,%r13,8), %xmm5   # y[j]
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r8,%r13,8)   # y[j] updated
    addq $8, %r10
    incq %r13
    jmp .Lcol_y

.Lrow_done:
    # restore r12 as i
    movq %r12, %rax
    xorl %edx, %edx
    divq %rsi                  # rdx:rax = i*n? Actually we had r12 = i*n*8, so divide by n*8
    # easier: just reload i from earlier
    # Actually we saved i in r12 but we messed it. We'll fix:
    # At this point r12 = i*n*8. We'll divide to get i:
    movq %r12, %rax
    movq %rsi, %rcx
    shlq $3, %rcx              # rcx = n*8
    xorl %edx, %edx
    divq %rcx                  # rax = i
    movq %rax, %r12
    incq %r12                  # i++
    jmp .Lrow_loop

.Lend:
    # restore registers and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size atax, .-atax
