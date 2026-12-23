    .text
    .globl bicg
    .type bicg,@function
bicg:
    # Arguments (SysV AMD64):
    #   rdi = m
    #   rsi = n
    #   rdx = A
    #   rcx = s
    #   r8  = q
    #   r9  = p
    #   r   (7th arg) passed on stack at 8(%rsp)
    #
    # Register usage inside the function:
    #   rdi = m            (constant, inner-loop bound)
    #   rsi = n             (constant, outer-loop bound)
    #   rdx = row pointer   (A + i*m, advanced by m each outer iteration)
    #   rcx = s base        (constant)
    #   r8  = q base        (constant)
    #   r9  = p base        (constant)
    #   r10 = r base        (constant, loaded from stack)
    #   r11 = i             (outer loop counter)
    #   rax = j             (inner loop counter)

    movq 8(%rsp), %r10        # r10 = r (7th argument, from stack)

    # ---- s[i] = 0.0 for i in [0, m) ----
    xorpd %xmm0, %xmm0
    xorl  %eax, %eax
.Lzero_loop:
    cmpq  %rdi, %rax
    jge   .Lzero_done
    movsd %xmm0, (%rcx,%rax,8)
    incq  %rax
    jmp   .Lzero_loop
.Lzero_done:

    # ---- outer loop over i in [0, n) ----
    xorl  %r11d, %r11d
.Louter_loop:
    cmpq  %rsi, %r11
    jge   .Louter_done

    movsd (%r10,%r11,8), %xmm1    # xmm1 = r[i]
    xorpd %xmm2, %xmm2             # xmm2 = q[i] accumulator

    xorl  %eax, %eax               # j = 0
.Linner_loop:
    cmpq  %rdi, %rax
    jge   .Linner_done

    movsd (%rdx,%rax,8), %xmm3     # xmm3 = A[i*m+j]
    movsd (%rcx,%rax,8), %xmm4     # xmm4 = s[j]

    movsd %xmm3, %xmm5
    mulsd %xmm1, %xmm5             # xmm5 = r[i] * A[i*m+j]
    addsd %xmm5, %xmm4             # xmm4 = s[j] + r[i]*A[i*m+j]
    movsd %xmm4, (%rcx,%rax,8)     # s[j] = xmm4

    movsd (%r9,%rax,8), %xmm6      # xmm6 = p[j]
    mulsd %xmm3, %xmm6             # xmm6 = A[i*m+j] * p[j]
    addsd %xmm6, %xmm2             # q[i] accumulator += xmm6

    incq  %rax
    jmp   .Linner_loop
.Linner_done:

    movsd %xmm2, (%r8,%r11,8)      # q[i] = accumulator

    # advance row pointer to next row: row_ptr += m*8
    leaq  (%rdx,%rdi,8), %rdx

    incq  %r11
    jmp   .Louter_loop
.Louter_done:

    ret
    .size bicg, .-bicg
