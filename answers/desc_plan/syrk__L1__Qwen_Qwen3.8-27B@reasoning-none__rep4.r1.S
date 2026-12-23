.text
.globl syrk
.type syrk, @function

syrk:
    # Arguments (System V):
    #   %rdi = n
    #   %rsi = m
    #   %xmm0 = alpha
    #   %xmm1 = beta
    #   %rdx = C (double*)
    #   %rcx = A (const double*)
    
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save alpha and beta to safe xmm registers
    movapd %xmm0, %xmm4    # %xmm4 = alpha
    movapd %xmm1, %xmm5    # %xmm5 = beta
    
    # Set up pointers and counters
    movq %rdx, %r12        # r12 = C base
    movq %rcx, %r13        # r13 = A base
    movq %rdi, %rbx        # rbx = n
    movq %rsi, %r14        # r14 = m
    
    # Outer loop: i from 0 to n-1
    xorq %rax, %rax        # i = 0
    
.Louter_loop:
    cmpq %rbx, %rax        # if i >= n, exit
    jge .Ldone
    
    # Compute base address of row i of C: C_i = C + i * n * 8
    movq %rbx, %r11
    salq $3, %r11          # r11 = n * 8
    imulq %rax, %r11       # r11 = i * n * 8
    leaq (%r12, %r11), %r15   # r15 = C_i (pointer to row i of C)
    
    # Compute base address of row i of A: A_i = A + i * m * 8
    movq %r14, %r11
    salq $3, %r11          # r11 = m * 8
    imulq %rax, %r11       # r11 = i * m * 8
    leaq (%r13, %r11), %r9  # r9 = A_i (pointer to row i of A)
    
    # Inner loop: j from 0 to i
    xorq %r8, %r8          # j = 0
    
.Linner_loop:
    cmpq %rax, %r8
    jg .Lnext_i             # if j > i, done with inner loop
    
    # A_j = A + j * m * 8
    movq %r14, %r11
    salq $3, %r11          # r11 = m * 8
    imulq %r8, %r11        # r11 = j * m * 8
    leaq (%r13, %r11), %r10  # r10 = A_j
    
    # Compute dot product: sum over k of A[i][k] * A[j][k]
    # Vectorized over k with SSE2 (2 doubles per iteration)
    # A_i = r9, A_j = r10
    # m = r14
    
    xorpd %xmm0, %xmm0     # accumulator = 0
    
    # Number of vector iterations: m / 2
    movq %r14, %r11
    shrq $1, %r11          # r11 = m / 2 (number of vector iterations)
    
    # Save A_i pointer for after k-loop
    movq %r9, %r15         # Wait, r15 is C_i. Let me use a different register.
    # Actually, I need to save A_i. Let me use the stack.
    pushq %r9              # Save A_i
    
    # k-loop: process m elements, 2 at a time
.Lk_loop:
    testq %r11, %r11
    jz .Lk_tail
    
    # Load 2 doubles from A_i and A_j
    movupd (%r9), %xmm1
    movupd (%r10), %xmm2
    mulpd %xmm2, %xmm1
    addpd %xmm1, %xmm0
    addq $16, %r9
    addq $16, %r10
    decq %r11
    jmp .Lk_loop

.Lk_tail:
    # If m is odd, handle the last single element
    movq %r14, %r11
    andq $1, %r11
    testq %r11, %r11
    jz .Lk_done
    
    # Handle last element scalarly
    movsd (%r9), %xmm1
    movsd (%r10), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
.Lk_done:
    popq %r9               # Restore A_i
    
    # Combine the two lanes of xmm0 to get the total sum
    # movhlpd is not valid; use shufpd or unpackhpd
    # Let's use:
    #   xmm1 = [lane1, lane0] of xmm0
    #   add lane1 to lane0
    
    # Method: use shufpd to swap lanes
    movapd %xmm0, %xmm1
    shufpd $0x1, %xmm1, %xmm1   # swap lanes: xmm1 = [xmm0[1], xmm0[0]]
    addsd %xmm1, %xmm0           # xmm0[0] = xmm0[0] + xmm0[1]
    # Now xmm0[0] = total dot product sum
    
    # Now compute: C[i][j] = beta * C[i][j] + alpha * sum
    # C[i][j] = C + i*n*8 + j*8
    movq %rbx, %r11
    salq $3, %r11
    imulq %rax, %r11
    addq %r8, %r11
    salq $3, %r11
    leaq (%r12, %r11), %r11   # r11 = &C[i][j]
    
    movupd (%r11), %xmm2       # Load C[i][j]
    
    # beta * C[i][j]:
    mulsd %xmm5, %xmm2         # xmm2[0] = beta * C[i][j]
    
    # alpha * sum:
    # xmm0[0] = sum
    # I need a separate register for alpha * sum
    movsd %xmm0, %xmm3       # xmm3[0] = sum
    mulsd %xmm4, %xmm3       # xmm3[0] = alpha * sum
    
    # Add:
    addsd %xmm3, %xmm2       # xmm2[0] = beta*C[i][j] + alpha*sum
    
    # Store back:
    movupd %xmm2, (%r11)
    
    # Next j
    incq %r8
    jmp .Linner_loop

.Lnext_i:
    # Next i
    incq %rax
    jmp .Louter_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size syrk, .-syrk
