	.text
	.globl bicg
	.type bicg, @function

bicg:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    movq %rsp, %rbp

    # Arguments:
    # %rdi = m
    # %rsi = n
    # %rdx = A
    # %rcx = s
    # %r8  = q
    # %r9  = p
    # (%rsp + 48) = r  (7th arg, after 6 pushes of 8 bytes = 48 bytes)

    # Save m and n to callee-saved registers
    movq %rdi, %r12      # r12 = m
    movq %rsi, %r13      # r13 = n (outer loop counter)

    # Save pointers to callee-saved registers
    movq %rcx, %r15      # r15 = s
    movq %r8, %rbx       # rbx = q
    movq %r9, %r14       # r14 = p
    movq 48(%rsp), %r11  # r11 = r

    # A_base is in %rdx. We will keep it in %rdx.

    # 1. Initialize s to 0
    # for (long i = 0; i < m; i++) s[i] = 0.0;
    testq %r12, %r12
    jle .L_end_s_init
    xorpd %xmm0, %xmm0
    movq %r15, %rax       # rax = s pointer
    movq %r12, %rcx       # rcx = counter
.L_s_init_loop:
    movsd %xmm0, (%rax)
    addq $8, %rax
    decq %rcx
    jne .L_s_init_loop
.L_end_s_init:

    # 2. Outer Loop: for i = 0; i < n; i++
    testq %r13, %r13
    jle .L_done

.L_outer:
    # Load r[i]
    movsd (%r11), %xmm1   # xmm1 = r[i]
    addq $8, %r11         # r_ptr++

    # Setup inner loop
    # s_ptr starts at s_base (%r15)
    movq %r15, %r10       # r10 = s_ptr (temp, volatile)
    # p_ptr starts at p_base (%r14)
    movq %r14, %r9        # r9 = p_ptr (temp)
    # A_row_ptr is %rdx (we will increment it at end of outer loop)
    
    # Inner loop counter
    movq %r12, %rcx       # rcx = m

    # Dot product accumulator
    xorpd %xmm0, %xmm0    # xmm0 = acc

    # Prepare r[i] broadcast for vector ops
    # We need [r, r] in a vector to use mulpd.
    shufpd $0x00, %xmm1, %xmm5  # xmm5 = [r, r, x, x]

    # Vector part (2 doubles per iter) if m >= 2
    cmpq $2, %rcx
    jl .L_scalar_inner

.L_vec_inner:
    # Load 2 doubles from A_row_ptr (%rdx)
    movupd (%rdx), %xmm2      # xmm2 = A[i, j..j+1]
    # Load 2 doubles from s_ptr (%r10)
    movupd (%r10), %xmm3      # xmm3 = s[j..j+1]
    # Load 2 doubles from p_ptr (%r9)
    movupd (%r9), %xmm4       # xmm4 = p[j..j+1]

    # Update dot product: acc += A * p
    # Do this first so we can keep A in xmm2 for the s update
    mulpd %xmm4, %xmm2        # xmm2 = A * p
    addpd %xmm0, %xmm2        # acc += A*p (xmm2 now holds updated acc)
    movpd %xmm2, %xmm0        # store back to acc (xmm0)

    # Now reload A for s update
    movupd (%rdx), %xmm2      # reload A
    # Update s: s += r[i] * A
    mulpd %xmm5, %xmm2        # xmm2 = A * r_vec
    addpd %xmm3, %xmm2        # xmm2 = s + A*r
    movupd %xmm2, (%r10)      # store s

    # Increment pointers
    addq $16, %rdx             # A_row_ptr += 16
    addq $16, %r10             # s_ptr += 16
    addq $16, %r9              # p_ptr += 16
    subq $2, %rcx              # m -= 2

    cmpq $2, %rcx
    jge .L_vec_inner

.L_scalar_inner:
    # Handle remainder (0 or 1 element)
    testq %rcx, %rcx
    jle .L_end_inner

    # 1 element left
    # A is at (%rdx)
    movsd (%rdx), %xmm2        # xmm2 = A[j]
    # s is at (%r10)
    movsd (%r10), %xmm3        # xmm3 = s[j]
    # p is at (%r9)
    movsd (%r9), %xmm4         # xmm4 = p[j]

    # Dot product: acc += A * p
    mulsd %xmm4, %xmm2        # xmm2 = A * p
    addsd %xmm0, %xmm2        # xmm2 = acc + A*p
    movsd %xmm2, %xmm0        # acc = xmm2

    # s update: s += r * A
    # Need A again
    movsd (%rdx), %xmm2        # xmm2 = A[j]
    mulsd %xmm1, %xmm2        # xmm2 = r * A
    addsd %xmm3, %xmm2        # xmm2 = s + r*A
    movsd %xmm2, (%r10)        # store s

.L_end_inner:
    # End of inner loop for this row
    # Reduce xmm0 (acc) to scalar
    # If vector path was used, xmm0 has [sum_lo, sum_hi]
    # If only scalar path, xmm0 has [sum, 0]
    # haddpd sums the two lanes.
    haddpd %xmm0, %xmm0        # xmm0 = [sum_lo + sum_hi, ...]

    # Store result to q[i]
    movsd %xmm0, (%rbx)
    addq $8, %rbx              # q_ptr++

    # Advance A_row_ptr to next row
    # A_base += m * 8
    movq %r12, %rax
    shlq $3, %rax              # rax = m * 8
    addq %rax, %rdx            # rdx = A_base + m*8

    # Decrement n
    decq %r13
    jg .L_outer

.L_done:
    # Restore registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size bicg, .-bicg
    .section .note.GNU-stack, "", @progbits
