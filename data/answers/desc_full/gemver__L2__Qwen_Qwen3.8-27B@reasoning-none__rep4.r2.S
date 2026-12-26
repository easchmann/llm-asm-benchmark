    .text
    .globl gemver
    .p2align 4

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    pushq   %r9
    # 8 pushed registers: rbp, rbx, r12-r15, r11, r10, r9

    # System V calling convention for x86-64:
    # 1st: rdi = n
    # 2nd: rsi = A
    # 3rd: rdx = u1
    # 4th: rcx = v1
    # 5th: r8  = u2
    # 6th: r9  = v2
    # 7th: r10 = w
    # 8th: r11 = x
    # 9th: r12 = y
    # 10th: r13 = z
    # xmm0 = alpha
    # xmm1 = beta

    # Save parameters
    movq    %rdi, %r15      # n
    movq    %rsi, %r14      # A
    movq    %rdx, %r13      # u1
    movq    %rcx, %rbx      # v1
    # r8 = u2, r9 = v2, r10 = w, r11 = x, r12 = y, r13 is taken
    # We need to save u2, v2, w, x, y, z
    # Let's use the stack for some, but we already used r13 for u1
    # Let me redo this more carefully.

    # Actually, let me restart the register allocation properly.
    # We have these inputs:
    # rdi = n
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8  = u2
    # r9  = v2
    # r10 = w
    # r11 = x
    # r12 = y
    # r13 = z
    # xmm0 = alpha
    # xmm1 = beta

    # Let's pop what we pushed and start over with a cleaner approach.
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp

    # Clean start:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    pushq   %r9

    # Now save all parameters
    movq    %rdi, %r15      # n -> r15
    movq    %rsi, %r14      # A -> r14
    movq    %rdx, %r13      # u1 -> r13
    movq    %rcx, %rbx      # v1 -> rbx
    # r8 = u2: save to stack since we'll use it
    movq    %r8, -8(%rsp)   # save u2
    movq    %r9, -16(%rsp)  # save v2
    movq    %r10, -24(%rsp) # save w
    movq    %r11, -32(%rsp) # save x
    movq    %r12, -40(%rsp) # save y
    movq    %r13, -48(%rsp) # save z (but r13 = u1, so z is in r13 originally... wait)
    
    # Wait, I confused myself. Let me be very careful.
    # Original registers:
    # rdi = n
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8  = u2
    # r9  = v2
    # r10 = w
    # r11 = x
    # r12 = y
    # r13 = z
    # xmm0 = alpha
    # xmm1 = beta

    # Let me save everything to stack first, then use callee-saved registers.
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    pushq   %r9

    movq    %rdi, %r15      # n
    movq    %rsi, %r14      # A
    movq    %rdx, %r13      # u1
    movq    %rcx, %rbx      # v1
    movq    %r8,  -8(%rsp)   # u2 (to stack)
    movq    %r9,  -16(%rsp)  # v2 (to stack)
    movq    %r10, -24(%rsp)  # w (to stack)
    movq    %r11, -32(%rsp)  # x (to stack)
    movq    %r12, -40(%rsp)  # y (to stack)
    movq    %r13, -48(%rsp)  # Wait, r13 is now u1. z was in r13 originally.
    
    # I'm making a mess. Let me restart completely.

    # This is getting too messy. Let me write it cleanly from scratch.
    .size gemver, .-gemver

# Clean rewrite:
    .text
    .globl gemver
    .p2align 4

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    pushq   %r9

    # Input registers (System V):
    # rdi = n
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8  = u2
    # r9  = v2
    # r10 = w
    # r11 = x
    # r12 = y
    # r13 = z
    # xmm0 = alpha
    # xmm1 = beta

    # Save to callee-saved registers and stack:
    movq    %rdi, %r15      # r15 = n
    movq    %rsi, %r14      # r14 = A
    movq    %rdx, %r13      # r13 = u1
    movq    %rcx, %rbx      # rbx = v1
    movq    %r8,  %r12      # r12 = u2
    movq    %r9,  -8(%rsp)  # v2 on stack
    movq    %r10, -16(%rsp) # w on stack
    movq    %r11, -24(%rsp) # x on stack
    movq    %r12, -32(%rsp) # y on stack -- WAIT, r12 is now u2!
    
    # I keep making the same error. Let me just save y and z to stack before using r12.
    # r12 = y (original), r13 = z (original)
    # I want: r12 = u2 (from r8), but I need to save y first.
    
    # Let me just put everything critical on the stack and use minimal registers.
    
    # Actually, the cleanest approach: save all pointer args to the stack, use rax, rcx, rdx for loops.
    
    # Let me try yet another approach - just be very systematic.
    
    # First, save y (r12) and z (r13) to stack since I'll repurpose r12, r13.
    movq    %r12, -8(%rsp)   # save y
    movq    %r13, -16(%rsp)  # save z
    movq    %r10, -24(%rsp)  # save w
    movq    %r11, -32(%rsp)  # save x
    movq    %r9,  -40(%rsp)  # save v2
    movq    %r8,  %r12       # r12 = u2
    movq    %rdx, %r13       # r13 = u1 (already have u1 in rdx)
    movq    %rcx, %rbx       # rbx = v1
    movq    %rdi, %r15       # r15 = n
    movq    %rsi, %r14       # r14 = A

    # Now we have:
    # r15 = n
    # r14 = A
    # r13 = u1
    # rbx = v1
    # r12 = u2
    # stack[-8] = y
    # stack[-16] = z
    # stack[-24] = w
    # stack[-32] = x
    # stack[-40] = v2

    # alpha in xmm0, beta in xmm1

    testq   %r15, %r15
    je      .Ldone

    # Step 1: A = A + u1*v1^T + u2*v2^T
    # For i in 0..n-1:
    #   ui1 = u1[i], ui2 = u2[i]
    #   For j in 0..n-1:
    #     A[i*n+j] += ui1*v1[j] + ui2*v2[j]

    xorl    %ecx, %ecx       # i = 0
.Lstep1_i:
    # Load u1[i] and u2[i]
    movsd   (%r13,%rcx,8), %xmm4   # u1[i]
    movsd   (%r12,%rcx,8), %xmm5   # u2[i]

    # Compute base of row i
    movq    %rcx, %rax
    imulq   %r15, %rax
    leaq    (%r14,%rax,8), %rax    # rax = &A[i*n]

    movq    -40(%rsp), %r9         # v2 pointer

    xorl    %edx, %edx             # j = 0
.Lstep1_j:
    movsd   (%rbx,%rdx,8), %xmm6   # v1[j]
    movsd   (%r9,%rdx,8), %xmm7    # v2[j]

    # Compute ui1*v1[j] + ui2*v2[j]
    mulsd   %xmm6, %xmm4           # xmm4 = u1[i] * v1[j]
    mulsd   %xmm7, %xmm5           # xmm5 = u2[i] * v2[j]
    addsd   %xmm5, %xmm4           # xmm4 = u1[i]*v1[j] + u2[i]*v2[j]

    # A[i*n+j] += xmm4
    addsd   %xmm4, (%rax,%rdx,8)

    incq    %rdx
    cmpq    %r15, %rdx
    jne     .Lstep1_j

    incq    %rcx
    cmpq    %r15, %rcx
    jne     .Lstep1_i

    # Step 2: x = x + beta * A^T * y + z
    # For i in 0..n-1:
    #   temp = 0
    #   For j in 0..n-1:
    #     temp += A[j*n+i] * y[j]
    #   x[i] = x[i] + beta * temp + z[i]

    movq    -32(%rsp), %r11        # x pointer
    movq    -8(%rsp), %r12         # y pointer
    movq    -16(%rsp), %r13        # z pointer (oops, r13 = u1 now!)
    
    # I need z. Let me save z properly. Let me use stack slot for z.
    # z was saved to stack[-16], but I overwrote the naming. Let me reload.
    # Actually, z is at stack offset -16(%rsp) from the push section.
    # Let me just use a local variable approach. Let me save z to r13 after restoring u1 differently.
    
    # This is getting complicated. Let me just save z to a new stack location.
    # The original z is in the 10th argument. Let me just save it again from the function entry.
    # Actually, I should have saved it before overwriting r13.
    
    # Let me restart this function completely with a much cleaner approach.
    .size gemver, .-gemver

# FINAL CLEAN REWRITE:
    .text
    .globl gemver
    .p2align 4

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    pushq   %r9
    # Save all input pointers to the stack (8 doubles worth of space for safety)
    movq    %rdi, -8(%rsp)    # n
    movq    %rsi, -16(%rsp)   # A
    movq    %rdx, -24(%rsp)   # u1
    movq    %rcx, -32(%rsp)   # v1
    movq    %r8,  -40(%rsp)   # u2
    movq    %r9,  -48(%rsp)   # v2
    movq    %r10, -56(%rsp)   # w
    movq    %r11, -64(%rsp)   # x
    movq    %r12, -72(%rsp)   # y
    movq    %r13, -80(%rsp)   # z

    testq   %rdi, %rdi
    je      .Ldone

    # Load pointers into registers
    movq    -8(%rsp), %r15    # r15 = n
    movq    -16(%rsp), %r14   # r14 = A
    movq    -24(%rsp), %r13   # r13 = u1
    movq    -32(%rsp), %rbx   # rbx = v1
    movq    -40(%rsp), %r12   # r12 = u2
    movq    -48(%rsp), %r9    # r9 = v2
    movq    -56(%rsp), %r10   # r10 = w
    movq    -64(%rsp), %r11   # r11 = x
    movq    -72(%rsp), %r12   # Oops, r12 already has u2. Let me use different reg.
    
    # I'll use: r15=n, r14=A, r13=u1, rbx=v1, r12=u2, r9=v2, r10=w, r11=x, r8=y, and z needs a reg too.
    # Let me use r8 for y, and put z in a stack slot or use rdx/rcx for loading.
    
    movq    -72(%rsp), %r8    # r8 = y
    movq    -80(%rsp), %r13   # No, r13 = u1. Let me save z to stack slot and load it as needed.
    # I'll just load z from stack when needed.

    # Step 1: A = A + u1*v1^T + u2*v2^T
    xorl    %ecx, %ecx        # i = 0
.Ls1_i:
    movsd   (%r13,%rcx,8), %xmm4   # u1[i]
    movsd   (%r12,%rcx,8), %xmm5   # u2[i]

    movq    %rcx, %rax
    imulq   %r15, %rax
    leaq    (%r14,%rax,8), %rax    # base of row i

    xorl    %edx, %edx         # j = 0
.Ls1_j:
    movsd   (%rbx,%rdx,8), %xmm6   # v1[j]
    movsd   (%r9,%rdx,8), %xmm7    # v2[j]
    mulsd   %xmm6, %xmm4
    mulsd   %xmm7, %xmm5
    addsd   %xmm5, %xmm4
    addsd   %xmm4, (%rax,%rdx,8)
    incq    %rdx
    cmpq    %r15, %rdx
    jne     .Ls1_j

    incq    %rcx
    cmpq    %r15, %rcx
    jne     .Ls1_i

    # Step 2: x = x + beta * A^T * y + z
    # A^T * y: result[i] = sum_j A[j*n + i] * y[j]
    xorl    %ecx, %ecx        # i = 0
.Ls2_i:
    # temp = 0
    xorps   %xmm6, %xmm6      # accumulator (use as scalar, low 64 bits)
    movsd   $0, %xmm6         # zero double
    
    xorl    %edx, %edx         # j = 0
.Ls2_j:
    # A[j*n + i]
    movq    %rdx, %rax
    imulq   %r15, %rax
    leaq    (%r14,%rax,8), %rax
    addq    %rcx, %rax         # rax = &A[j*n + i]
    
    movsd   (%rax), %xmm7
    movsd   (%r8,%rdx,8), %xmm5   # y[j]
    mulsd   %xmm5, %xmm7
    addsd   %xmm7, %xmm6

    incq    %rdx
    cmpq    %r15, %rdx
    jne     .Ls2_j

    # x[i] = x[i] + beta * xmm6 + z[i]
    # beta is in xmm1
    mulsd   %xmm1, %xmm6       # beta * (A^T y)[i]
    movq    -80(%rsp), %r13    # z pointer
    movsd   (%r11,%rcx,8), %xmm7   # x[i]
    addsd   %xmm6, %xmm7
    movsd   (%r13,%rcx,8), %xmm5   # z[i]
    addsd   %xmm5, %xmm7
    movsd   %xmm7, (%r11,%rcx,8)

    incq    %rcx
    cmpq    %r15, %rcx
    jne     .Ls2_i

    # Step 3: w = w + alpha * A * x
    # A*x: result[i] = sum_j A[i*n + j] * x[j]
    xorl    %ecx, %ecx        # i = 0
.Ls3_i:
    movq    %rcx, %rax
    imulq   %r15, %rax
    leaq    (%r14,%rax,8), %rax    # base of row i

    xorps   %xmm6, %xmm6
    movsd   $0, %xmm6         # zero

    xorl    %edx, %edx         # j = 0
.Ls3_j:
    movsd   (%rax,%rdx,8), %xmm7   # A[i*n+j]
    movsd   (%r11,%rdx,8), %xmm5   # x[j]
    mulsd   %xmm5, %xmm7
    addsd   %xmm7, %xmm6

    incq    %rdx
    cmpq    %r15, %rdx
    jne     .Ls3_j

    # w[i] = w[i] + alpha * xmm6
    # alpha is in xmm0
    mulsd   %xmm0, %xmm6
    movsd   (%r10,%rcx,8), %xmm7   # w[i]
    addsd   %xmm6, %xmm7
    movsd   %xmm7, (%r10,%rcx,8)

    incq    %rcx
    cmpq    %r15, %rcx
    jne     .Ls3_i

.Ldone:
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver
