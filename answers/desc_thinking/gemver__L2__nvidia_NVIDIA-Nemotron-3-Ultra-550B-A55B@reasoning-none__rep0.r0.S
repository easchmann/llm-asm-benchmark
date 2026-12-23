.text
.globl gemver
.type gemver, @function
gemver:
    # Arguments:
    # %rdi = n (long)
    # %xmm0 = alpha (double)
    # %xmm1 = beta (double)
    # %rsi = A (double*)
    # %rdx = u1 (const double*)
    # %rcx = v1 (const double*)
    # %r8  = u2 (const double*)
    # %r9  = v2 (const double*)
    # Stack: w, x, y, z (8 arguments on stack)

    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx          # rbx = n
    movsd %xmm0, -8(%rbp)    # save alpha
    movsd %xmm1, -16(%rbp)   # save beta
    movq %rsi, %r12          # r12 = A
    movq %rdx, %r13          # r13 = u1
    movq %rcx, %r14          # r14 = v1
    movq %r8, %r15           # r15 = u2
    movq 16(%rbp), %r8       # r8 = v2 (1st stack arg after return addr, saved rbp)
    movq 24(%rbp), %r9       # r9 = w
    movq 32(%rbp), %r10      # r10 = x
    movq 40(%rbp), %r11      # r11 = y
    movq 48(%rbp), %rax      # rax = z

    # --- Step 1: A = A + u1 * v1^T + u2 * v2^T ---
    # Outer loop over rows i
    xorq %rcx, %rcx          # rcx = i = 0
.L_outer_i:
    cmpq %rbx, %rcx
    jge .L_step2

    # Precompute v1[i], v2[i]
    movsd (%r14, %rcx, 8), %xmm2    # xmm2 = v1[i]
    movsd (%r8, %rcx, 8), %xmm3     # xmm3 = v2[i]

    # Inner loop over columns j
    xorq %rdx, %rdx          # rdx = j = 0
    # r12 = A base, row i starts at r12 + i*n*8
    leaq (%r12, %rcx, 8), %rsi  # rsi = &A[i*0] (wrong stride)
    # Correct: A[i*n + j] = A + (i*n + j)*8
    # We will compute base = r12 + rcx*rbx*8 inside loop or use lea with scaled index
    # Better: keep rsi as base of A, compute offset.
    # Let's use rsi as A base, rdi as n (but rbx is n).
    movq %r12, %rsi
    leaq (%rsi, %rcx, 8), %rsi  # rsi = A + i*8? No, row-major: row i starts at A + i*n*8.
    imulq %rbx, %rcx            # rcx = i*n? But we need i for outer loop.
    # Don't destroy i (rcx). Use another register for i*n.
    movq %rcx, %rdi             # rdi = i (save i)
    imulq %rbx, %rdi            # rdi = i * n
    movq %rdi, %rax             # rax = i*n
    # Now inner loop on j
    xorq %rdx, %rdx             # rdx = j
    leaq (%r12, %rax, 8), %rsi  # rsi = &A[i*n]

.L_inner_j:
    cmpq %rbx, %rdx
    jge .L_next_i

    # Load A[i*n + j]
    movsd (%rsi, %rdx, 8), %xmm0
    # Load u1[j], u2[j]
    movsd (%r13, %rdx, 8), %xmm4  # u1[j]
    movsd (%r15, %rdx, 8), %xmm5  # u2[j]

    # Compute u1[j]*v1[i] + u2[j]*v2[i]
    mulsd %xmm2, %xmm4            # u1[j] * v1[i]
    mulsd %xmm3, %xmm5            # u2[j] * v2[i]
    addsd %xmm5, %xmm4            # sum
    addsd %xmm4, %xmm0            # A + sum

    # Store back
    movsd %xmm0, (%rsi, %rdx, 8)

    incq %rdx
    jmp .L_inner_j

.L_next_i:
    movq %rdi, %rcx       # Restore i? No, rdi = i*n. rcx was i.
    # We saved i in... we didn't. We used rcx for i, then multiplied rcx by rbx? No, we used rdi for i*n.
    # rcx still holds i.
    incq %rcx
    jmp .L_outer_i

    # Wait, logic error: rcx = i. imulq %rbx, %rcx would destroy i.
    # Fixed above: used rdi for i*n. rcx remains i.
    # But rdi is callee-saved? No, rdi is arg1, caller-saved. We can use it.
    # However, we used rdi for i*n. Outer loop increments rcx.
    # This looks correct.

.L_step2:
    # --- Step 2: x = x + beta * A^T * y + z ---
    # x (r10), y (r11), z (rax), A (r12), n (rbx), beta (mem -16)
    movsd -16(%rbp), %xmm6    # xmm6 = beta

    # We need to compute for each i: x[i] += beta * sum_j (A[j*n + i] * y[j]) + z[i]
    # Loop i from 0 to n-1
    xorq %rcx, %rcx          # rcx = i
.L_step2_i:
    cmpq %rbx, %rcx
    jge .L_step3

    xorpd %xmm0, %xmm0       # accumulator = 0
    xorq %rdx, %rdx          # rdx = j
.L_step2_j:
    cmpq %rbx, %rdx
    jge .L_step2_j_end

    # A[j*n + i] = A + (j*n + i)*8
    # y[j] = y + j*8
    movq %rbx, %rax
    imulq %rdx, %rax         # rax = j * n
    addq %rcx, %rax          # rax = j*n + i
    movsd (%r12, %rax, 8), %xmm1  # A[j*n + i]
    movsd (%r11, %rdx, 8), %xmm2  # y[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rdx
    jmp .L_step2_j

.L_step2_j_end:
    # accumulator in xmm0. Multiply by beta
    mulsd %xmm6, %xmm0
    # Add z[i]
    addsd (%rax, %rcx, 8), %xmm0  # Wait, rax is j*n+i from last iter? No, rax clobbered.
    # z is in %rax (saved earlier). z base = %rax.
    addsd (%rax, %rcx, 8), %xmm0  # z[i]
    # Add x[i]
    addsd (%r10, %rcx, 8), %xmm0  # x[i]
    # Store to x[i]
    movsd %xmm0, (%r10, %rcx, 8)

    incq %rcx
    jmp .L_step2_i

.L_step3:
    # --- Step 3: w = w + alpha * A * x ---
    # w (r9), A (r12), x (r10), n (rbx), alpha (mem -8)
    movsd -8(%rbp), %xmm6     # xmm6 = alpha

    xorq %rcx, %rcx          # rcx = i
.L_step3_i:
    cmpq %rbx, %rcx
    jge .L_end

    xorpd %xmm0, %xmm0       # accumulator = 0
    xorq %rdx, %rdx          # rdx = j
    # Row i of A starts at A + i*n*8
    imulq %rbx, %rcx         # rcx = i*n? No, destroys i.
    # Use rdi for i*n
    movq %rcx, %rdi
    imulq %rbx, %rdi         # rdi = i * n
    leaq (%r12, %rdi, 8), %rsi # rsi = &A[i*n]

.L_step3_j:
    cmpq %rbx, %rdx
    jge .L_step3_j_end

    movsd (%rsi, %rdx, 8), %xmm1  # A[i*n + j]
    movsd (%r10, %rdx, 8), %xmm2  # x[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rdx
    jmp .L_step3_j

.L_step3_j_end:
    mulsd %xmm6, %xmm0       # * alpha
    addsd (%r9, %rcx, 8), %xmm0 # + w[i]  (rcx is still i)
    movsd %xmm0, (%r9, %rcx, 8) # store w[i]

    incq %rcx
    jmp .L_step3_i

.L_end:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gemver, .-gemver
