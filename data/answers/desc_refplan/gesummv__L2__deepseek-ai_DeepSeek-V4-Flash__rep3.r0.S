    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # System V: n = rdi, alpha = xmm0, beta = xmm1
    # A = rsi, B = rdx, tmp = rcx, x = r8, y = r9

    # Save callee-saved registers we might use
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    # (not strictly needed with this plan, but safe)

    # Compute row stride: 8 * n bytes
    movq %rdi, %r10        # r10 = n
    shlq $3, %r10          # r10 = 8 * n

    # Compute n & -4 -> number of vector iterations * 4
    movq %rdi, %rax
    andq $-4, %rax         # rax = n & ~3

    # Outer loop over rows: i from 0 to n-1
    xorl %r11d, %r11d      # i = 0 (r11d is low 32 bits, upper zeroed)
    movq %rdi, %r12        # r12 = n (loop count)
    xorl %ebp, %ebp        # zero upper bits, but we'll use rbp = i*8 later

.Lrow_loop:
    cmpq %r12, %r11        # while (i < n)
    jge .Ldone

    # Zero accumulators
    vxorpd %ymm2, %ymm2, %ymm2  # A sum
    vxorpd %ymm3, %ymm3, %ymm3  # B sum

    # Vector loop: j = 0 .. rax-1 step 4
    xorl %r13d, %r13d      # j = 0
    cmpq %rax, %r13
    jge .Lscalar

.Lvector_loop:
    # Load x[j..j+3] into ymm4
    vmovupd (%r8,%r13,8), %ymm4   # x + 8*j

    # A row element (j..j+3) multiplies
    vmovupd (%rsi,%r13,8), %ymm5   # A[i][j..j+3]
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    # B row element (j..j+3) multiplies
    vmovupd (%rdx,%r13,8), %ymm5   # B[i][j..j+3]
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm3, %ymm3

    addq $4, %r13          # j += 4
    cmpq %rax, %r13
    jl .Lvector_loop

.Lscalar:
    # Reduce ymm2 and ymm3 to scalars
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2    # lower 128 of ymm2 contains sums
    vextractf128 $1, %ymm3, %xmm4
    vaddpd %xmm4, %xmm3, %xmm3

    # HADD style: add low/high 64-bit lanes
    vpermilpd $1, %xmm2, %xmm4    # swap low/high
    vaddpd %xmm4, %xmm2, %xmm2    # now both lanes contain sum
    vpermilpd $1, %xmm3, %xmm4
    vaddpd %xmm4, %xmm3, %xmm3

    # Now each 128-bit lane has the totals:
    # xmm2 = [A_sum, A_sum], xmm3 = [B_sum, B_sum]

    # Scalar tail: j from rax (if any) to n-1
    movq %rax, %r13        # start j at rax
    jmp .Lscalar_test

.Lscalar_loop:
    # A[i][j] * x[j] -> add to xmm2 (lower 64 bits)
    movsd (%rsi,%r13,8), %xmm4
    mulsd (%r8,%r13,8), %xmm4
    addsd %xmm4, %xmm2

    # B[i][j] * x[j] -> add to xmm3
    movsd (%rdx,%r13,8), %xmm4
    mulsd (%r8,%r13,8), %xmm4
    addsd %xmm4, %xmm3

    incq %r13

.Lscalar_test:
    cmpq %rdi, %r13
    jl .Lscalar_loop

    # Compute y[i] = alpha * A_sum + beta * B_sum
    # xmm2[0] = A_sum, xmm3[0] = B_sum
    vmovddup %xmm2, %xmm4    # A_sum in both lanes
    vmulpd %xmm0, %xmm4, %xmm4   # alpha*A
    vmovddup %xmm3, %xmm5
    vmulpd %xmm1, %xmm5, %xmm5   # beta*B
    vaddpd %xmm4, %xmm5, %xmm5   # (alpha*A + beta*B) in both lanes

    # Store tmp[i] = A_sum
    movsd %xmm2, (%rcx,%r11,8)   # tmp + 8*i
    # Store y[i]
    movsd %xmm5, (%r9,%r11,8)    # y + 8*i

    # Advance row pointers by 8*n
    addq %r10, %rsi
    addq %r10, %rdx

    # Next i
    incq %r11
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    # Restore callee-saved
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size gesummv, .-gesummv
