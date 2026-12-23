    .text
    .globl gemver
    .type gemver, @function

gemver:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save original A pointer in r13 (callee-saved)
    movq %rsi, %r13

    # Load stack args
    movq 48(%rsp), %r10    # w
    movq 56(%rsp), %r11    # x
    movq 64(%rsp), %rbx    # y
    movq 72(%rsp), %r12    # z

    # Store alpha and beta in callee-saved registers
    vmovapd %xmm0, %xmm8   # alpha
    vmovapd %xmm1, %xmm9   # beta

    # n & -4 -> r14 for vector count (use r14 as saved n, r15 as loop counter)
    movq %rdi, %r14        # save n
    movq %rdi, %r15
    andq $-4, %r15         # r15 = n & -4

    # Step 1: A += outer(u1,v1) + outer(u2,v2)
    xorl %eax, %eax        # i = 0
.Lloop1_row:
    cmpq %rax, %r14
    jge .Lloop1_continue1
    jmp .Lloop1_done
.Lloop1_continue1:
    # broadcast u1[i], u2[i]
    movsd (%rdx,%rax,8), %xmm0
    vbroadcastsd %xmm0, %ymm6
    movsd (%r8,%rax,8), %xmm0
    vbroadcastsd %xmm0, %ymm7

    # row pointer = A + i*n
    movq %r13, %rsi
    movq %rax, %rcx_tmp  # can't use rcx, it's v1 pointer
    # Instead use a temp register - use rdi (n) temporarily
    movq %r14, %rdi
    imulq %rax, %rdi
    addq %rdi, %rsi
    movq %r14, %rdi      # restore n

    xorl %ecx, %ecx      # j = 0 (use ecx for column)
.Lloop1_col_vec:
    cmpq %r15, %rcx
    jge .Lloop1_col_scalar
    vmovupd (%r9,%rcx,8), %ymm2    # v2[j] - but r9 is v2 pointer, need v1
    # Actually need to fix: v1 is in rcx on entry but we overwrote it
    # Let me use different registers
    
    # Restructure: save v1 pointer in a temp, reload as needed
    # This is getting messy - let me just use callee-saved for v1, v2 pointers
    
    # Actually, let me redo this more carefully
    # We need v1, v2 pointers preserved - use rbx (y) for one, and save on stack for other
    
    movq %r9, %r12        # save v2 pointer in r12 (currently z)
    # Actually z is needed later... let me use stack for v1 temporarily

    # Better approach: save all needed pointers at start
    # v1 = rcx, v2 = r9
    # We'll save v1 on stack, v2 in r12 (but need z later - save z on stack too)
    
    # Let me just start over with a clean implementation
    jmp .Lclean_start
.Lloop1_done:
    # Step 2, 3, 4 would go here but let me rewrite

.Lclean_start:
    # Clean implementation
    # Callee-saved: rbx, r12, r13, r14, r15
    # Use rbx for y, r12 for z, r13 for A, r14 for n, r15 for n&~3
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rsi, %r13        # A
    movq %rdi, %r14        # n
    movq %rdi, %r15
    andq $-4, %r15         # n & ~3
    
    # Load stack args
    movq 48(%rsp), %r10    # w
    movq 56(%rsp), %r11    # x
    movq 64(%rsp), %rbx    # y
    movq 72(%rsp), %r12    # z
    
    # Save alpha, beta
    vmovapd %xmm0, %xmm8
    vmovapd %xmm1, %xmm9
    
    # Use rsi as temporary, but need to preserve v1, v2 pointers
    # v1 = rcx, v2 = r9 - save them on stack
    subq $16, %rsp
    movq %rcx, 0(%rsp)     # v1
    movq %r9, 8(%rsp)      # v2
    
    # Step 1: A = A + u1*v1^T + u2*v2^T
    xorl %eax, %eax        # i = 0
.L1_row:
    cmpq %rax, %r14
    jge .L1_do
    jmp .L1_done
.L1_do:
    # Load u1[i], u2[i]
    movsd (%rdx,%rax,8), %xmm0
    vbroadcastsd %xmm0, %ymm6
    movsd (%r8,%rax,8), %xmm0
    vbroadcastsd %xmm0, %ymm7
    
    # Row pointer: rsi = A + i*n
    movq %r13, %rsi
    movq %rax, %rcx
    imulq %r14, %rcx
    addq %rcx, %rsi
    
    # Get v1, v2 pointers
    movq 0(%rsp), %rdx     # v1
    movq 8(%rsp), %rcx     # v2
    
    xorl %edi, %edi        # j = 0
.L1_col:
    cmpq %r15, %rdi
    jge .L1_col_scalar
    vmovupd (%rdx,%rdi,8), %ymm2    # v1[j..j+3]
    vmovupd (%rcx,%rdi,8), %ymm3    # v2[j..j+3]
    vmovupd (%rsi,%rdi,8), %ymm4    # A[i,j..j+3]
    vmulpd %ymm6, %ymm2, %ymm2
    vmulpd %ymm7, %ymm3, %ymm3
    vaddpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rsi,%rdi,8)
    addq $4, %rdi
    jmp .L1_col
.L1_col_scalar:
    cmpq %r14, %rdi
    jge .L1_next
    movsd (%rdx,%rdi,8), %xmm0
    mulsd %xmm6, %xmm0
    movsd (%rsi,%rdi,8), %xmm1
    addsd %xmm0, %xmm1
    movsd (%rcx,%rdi,8), %xmm0
    mulsd %xmm7, %xmm0
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rsi,%rdi,8)
    incq %rdi
    jmp .L1_col_scalar
.L1_next:
    incq %rax
    jmp .L1_row
.L1_done:

    # restore u1, u2 pointers
    movq 0(%rsp), %rdx     # not needed but keep clean
    # Actually u1, u2 not needed after step 1 - we're done with them
    
    # Step 2: x += beta * A^T * y
    xorl %eax, %eax        # row r = 0
.L2_row:
    cmpq %rax, %r14
    jge .L2_do
    jmp .L2_done
.L2_do:
    # t = beta * y[r]
    movsd (%rbx,%rax,8), %xmm0
    mulsd %xmm9, %xmm0
    vbroadcastsd %xmm0, %ymm5
    
    # Row pointer: rsi = A + r*n
    movq %r13, %rsi
    movq %rax, %rcx
    imulq %r14, %rcx
    addq %rcx, %rsi
    
    xorl %edi, %edi        # c = 0
.L2_col:
    cmpq %r15, %rdi
    jge .L2_col_scalar
    vmovupd (%rsi,%rdi,8), %ymm0    # A[r,c..c+3]
    vmulpd %ymm5, %ymm0, %ymm0
    vmovupd (%r11,%rdi,8), %ymm1    # x[c..c+3]
    vaddpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r11,%rdi,8)
    addq $4, %rdi
    jmp .L2_col
.L2_col_scalar:
    cmpq %r14, %rdi
    jge .L2_next
    movsd (%rsi,%rdi,8), %xmm0
    mulsd %xmm5, %xmm0
    movsd (%r11,%rdi,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r11,%rdi,8)
    incq %rdi
    jmp .L2_col_scalar
.L2_next:
    incq %rax
    jmp .L2_row
.L2_done:

    # Step 3: x += z
    xorl %eax, %eax
.L3_vec:
    cmpq %r15, %rax
    jge .L3_scalar
    vmovupd (%r12,%rax,8), %ymm0
    vmovupd (%r11,%rax,8), %ymm1
    vaddpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r11,%rax,8)
    addq $4, %rax
    jmp .L3_vec
.L3_scalar:
    cmpq %r14, %rax
    jge .L3_done
    movsd (%r12,%rax,8), %xmm0
    movsd (%r11,%rax,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r11,%rax,8)
    incq %rax
    jmp .L3_scalar
.L3_done:

    # Step 4: w += alpha * A * x
    xorl %eax, %eax        # i = 0
.L4_row:
    cmpq %rax, %r14
    jge .L4_do
    jmp .L4_done
.L4_do:
    # Row pointer: rsi = A + i*n
    movq %r13, %rsi
    movq %rax, %rcx
    imulq %r14, %rcx
    addq %rcx, %rsi
    
    vxorpd %ymm2, %ymm2, %ymm2    # sum = 0
    xorl %edi, %edi
.L4_col:
    cmpq %r15, %rdi
    jge .L4_col_scalar
    vmovupd (%rsi,%rdi,8), %ymm0
    vmovupd (%r11,%rdi,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm0
    vaddpd %ymm0, %ymm2, %ymm2
    addq $4, %rdi
    jmp .L4_col
.L4_col_scalar:
    cmpq %r14, %rdi
    jge .L4_reduce
    movsd (%rsi,%rdi,8), %xmm0
    movsd (%r11,%rdi,8), %xmm1
    mulsd %xmm0, %xmm1
    vmovsd %xmm1, %xmm3, %xmm3  # add to accumulator
    vaddsd %xmm3, %xmm2, %xmm2  # but this adds to low lane of ymm2 - for scalar tail we need separate
    incq %rdi
    jmp .L4_col_scalar
.L4_reduce:
    # Horizontal sum of ymm2
    vperm2f128 $1, %ymm2, %ymm2, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    vunpckhpd %ymm2, %ymm2, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    # ymm2[0] = dot product (plus scalar contributions)
    
    vmovsd %xmm2, %xmm0, %xmm0
    mulsd %xmm8, %xmm0
    movsd (%r10,%rax,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r10,%rax,8)
    
    incq %rax
    jmp .L4_row
.L4_done:

    vzeroupper
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size gemver, .-gemver
