.section .text
.globl bicg
.type bicg, @function

bicg:
    # System V AMD64 ABI
    # %edi = m
    # %esi = n
    # %edx = A (n x m, row-major)
    # %rcx = s (length m, output)
    # %r8  = q (length n, output)
    # %r9  = p (length m, input)
    # 7th arg on stack: r (length n, input)

    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp

    # Load r pointer from stack
    # After 5 pushes, RSP = X - 40 where X was entry RSP
    # [X+8] = r, so [RSP+56] = r
    movq 56(%rsp), %r12      # r -> r12

    # Save arguments to callee-saved regs
    movl %edi, %r14d         # m -> r14 (lower 32 bits)
    movl %esi, %r15d         # n -> r15
    movq %rcx, %rbx           # s -> rbx
    movq %rdx, %r13           # A -> r13 (current row base)

    # Zero s (length m)
    # s is in %rbx, m is in %r14
    testq %r14, %r14
    je .Lzero_done

    vpxor %ymm0, %ymm0, %ymm0  # Zero vector in ymm0

    movq %rbx, %r10             # temp ptr for s
    movq %r14, %r11             # count

.Lzero_s_loop:
    cmpq $4, %r11
    jl .Lzero_s_tail
    vmovupd %ymm0, (%r10)
    addq $32, %r10
    subq $4, %r11
    jmp .Lzero_s_loop

.Lzero_s_tail:
    testq %r11, %r11
    je .Lzero_done
    vmovsd %xmm0, (%r10)
    addq $8, %r10
    subq $1, %r11
    jmp .Lzero_s_tail

.Lzero_done:

    # Main loop over rows i = 0 to n-1
    testq %r15, %r15
    je .Ldone

.Louter_loop:
    # Load r_i and broadcast to ymm1
    vbroadcastsd (%r12), %ymm1

    # Initialize acc_q to 0
    vpxor %ymm2, %ymm2, %ymm2   # acc_q in ymm2

    # Inner loop over columns j
    # %r13 points to current A[i][0]
    # %r9 points to p[0]
    # %rbx points to s[0]
    # %r14 = m
    movq %r13, %r10              # A_curr
    movq %r9, %r11               # p_curr
    movq %rbx, %rax              # s_curr
    movq %r14, %rcx              # counter for j (m)

    testq %rcx, %rcx
    je .Linner_end

.Linner_loop:
    cmpq $4, %rcx
    jl .Linner_tail
    # Vector body
    vmovupd (%r10), %ymm0        # Load A_vec
    vmovupd (%r11), %ymm3        # Load p_vec
    vmovupd (%rax), %ymm4        # Load s_vec

    # acc_q += A * p
    vmulpd %ymm3, %ymm0, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    # s_new = s + A * r_i
    vmulpd %ymm1, %ymm0, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rax)

    # Update pointers
    addq $32, %r10
    addq $32, %r11
    addq $32, %rax
    subq $4, %rcx
    jmp .Linner_loop

.Linner_tail:
    testq %rcx, %rcx
    je .Linner_end

.Linner_tail_loop:
    vmovsd (%r10), %xmm5         # A
    vmovsd (%r11), %xmm6         # p
    vmovsd (%rax), %xmm7         # s

    # q part: acc += A*p
    vmulsd %xmm6, %xmm5, %xmm8
    vaddsd %xmm8, %xmm2          # Add to low 64 bits of ymm2 (xmm2 is lower 128)

    # s part: s = s + A*r_i
    vmulsd %xmm1, %xmm5, %xmm8   # r_i * A (xmm1 is low part of ymm1)
    vaddsd %xmm8, %xmm7          # s = s + A*r_i
    vmovsd %xmm7, (%rax)

    addq $8, %r10
    addq $8, %r11
    addq $8, %rax
    subq $1, %rcx
    testq %rcx, %rcx
    jnz .Linner_tail_loop

.Linner_end:
    # Horizontal sum of ymm2 to get q[i]
    # ymm2 contains 4 partial sums (as doubles in 256 bits)
    # We need to sum all 4 doubles.
    
    # Extract low and high 128-bit halves
    vmovdqu %xmm2, %xmm0         # Low 128 bits of ymm2
    vextractf128 $1, %ymm2, %xmm1 # High 128 bits of ymm2
    vaddpd %xmm1, %xmm0          # xmm0 = [a+c, b+d]
    
    # Sum the two doubles in xmm0
    vshufpd $0b0101, %xmm0, %xmm1 # Swap 64-bit lanes: xmm1 = [b+d, a+c]
    vaddpd %xmm1, %xmm0           # xmm0 = [sum, sum]
    
    # Store result
    vmovsd %xmm0, (%r8)

    # Update pointers for next row
    addq $8, %r8                 # q += 1
    addq $8, %r12                # r += 1

    # A += m * 8
    movq %r14, %rcx
    imulq $8, %rcx
    addq %rcx, %r13

    decq %r15
    testq %r15, %r15
    jnz .Louter_loop

.Ldone:
    # Epilogue
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size bicg, .-bicg
.section .note.GNU-stack,"",@progbits
