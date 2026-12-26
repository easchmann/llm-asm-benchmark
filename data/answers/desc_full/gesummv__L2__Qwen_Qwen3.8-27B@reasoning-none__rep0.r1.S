    .text
    .globl gesummv
    .type gesummv, @function
    .p2align 4

gesummv:
    # Args (System V AMD64 ABI):
    # rdi = n
    # rsi = alpha (double, in memory)
    # rdx = beta  (double, in memory)
    # rcx = A (ptr)
    # r8  = B (ptr)
    # r9  = tmp (ptr)
    # [rsp+8]  = x (ptr)
    # [rsp+16] = y (ptr)

    # Save callee-saved registers we'll use
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    pushq   %r10
    pushq   %r11
    movq    %rsp, %rbp

    # After 7 pushes (56 bytes), original stack args are at:
    # original [rsp+8]  = x  -> now [rbp+8+56] = [rbp+64]
    # original [rsp+16] = y  -> now [rbp+16+56] = [rbp+72]
    movq    64(%rbp), %r12     # x
    movq    72(%rbp), %r13     # y

    movq    %rdi, %r14         # n
    movq    %rcx, %rbx         # A
    movq    %r8,  %r10         # B
    movq    %r9,  %r11         # tmp

    # Load alpha and beta
    movsd   (%rsi), %xmm4      # alpha
    movsd   (%rdx), %xmm5      # beta

    # Phase 1: tmp[i] = dot(A_row_i, x) for i = 0..n-1
    xorl    %r8d, %r8d         # i = 0
.Lp1_outer:
    cmpq    %r8, %r14
    jge     .Lp2_outer

    # Row pointer for A: A + i*n
    movq    %r14, %rax
    imulq   %r8, %rax
    leaq    (%rbx,%rax,8), %rcx    # A + i*n (using 8-byte elements... wait, A is double*)
    # Actually A is double**, so each element is 8 bytes. A[i*n+j] is at A + i*n + j.
    # But A is a pointer to the first element. So A[i*n+j] = *(A + i*n + j)
    # So the address is A + (i*n + j) * 8
    # Let me redo: A pointer, element (i,j) at A[i*n+j], which is byte offset (i*n+j)*8
    movq    %r14, %rax
    imulq   %r8, %rax
    leaq    (%rbx,%rax,8), %rcx    # This gives A + i*n*8, which is wrong for n>1
    # Wait, no. If A is a pointer to a flat array of n*n doubles, then A[i*n+j] is at A + (i*n+j)*8.
    # So for row i, the base is A + i*n*8. Let me compute that.
    movq    %r14, %rax
    imulq   %r8, %rax
    movq    %rax, %rax          # already have i*n
    # Address = A + i*n*8
    leaq    (%rbx,%rax,8), %rcx   # This is A + i*n*8. Hmm, but rax = i*n, so rax*8 = i*n*8. Yes.

    # Inner dot product loop
    xorl    %esi, %esi         # j = 0
    pxor    %xmm0, %xmm0       # acc0 (even pair accumulator)
    pxor    %xmm1, %xmm1       # acc1 (for odd element)

    # Process 2 doubles at a time
    movq    %r14, %rdx
    shrq    $1, %rdx           # n/2 pair iterations
.Lp1_inner:
    testq   %rdx, %rdx
    jz      .Lp1_odd
    movapd  (%rcx,%rsi,8), %xmm2
    movapd  (%r12,%rsi,8), %xmm3
    mulpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0
    addq    $16, %rsi
    decq    %rdx
    jmp     .Lp1_inner
.Lp1_odd:
    # Handle odd element if n is odd
    movq    %r14, %rax
    andq    $1, %rax
    jz      .Lp1_combine
    movsd   (%rcx,%rsi,8), %xmm2
    movsd   (%r12,%rsi,8), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
.Lp1_combine:
    # Combine: xmm0 has [a0+e0, a1+e1] where e's are even, o's are odd? No.
    # Actually with mulpd/addpd, xmm0[0] = sum of A[i*2k]*x[2k] for all k
    #             xmm0[1] = sum of A[i*2k+1]*x[2k+1] for all k
    # If n is odd, xmm1[0] = A[i*(n-1)]*x[n-1]
    # So total = xmm0[0] + xmm0[1] + (xmm1[0] if odd)
    # Use shufpd to combine
    movhlps %xmm0, %xmm1      # xmm1 = [xmm0[1], xmm1[0]]  -- this is wrong, shufpd selects from xmm0 and xmm1
    # Let me use a different approach
    # Combine xmm0[0] and xmm0[1]:
    movapd  %xmm0, %xmm2
    shufpd  $0x1, %xmm0, %xmm0   # xmm0 = [xmm0[0], xmm0[0]]
    addsd   %xmm2, %xmm0         # xmm0 = [xmm0[0]+xmm0[1], xmm0[0]]
    # Now xmm0[0] = sum of all pair contributions
    # Add odd if needed
    movsd   %xmm1, %xmm1         # xmm1[0] is the odd contribution (0 if even)
    addsd   %xmm1, %xmm0
    # Store to tmp[i]
    movsd   %xmm0, (%r11,%r8,8)

    incq    %r8
    jmp     .Lp1_outer

.Lp2_outer:
    # Phase 2: y[i] = alpha * tmp[i] + beta * dot(B_row_i, x)
    xorl    %r8d, %r8d         # i = 0
.Lp2_outer_loop:
    cmpq    %r8, %r14
    jge     .Ldone

    # Row pointer for B: B + i*n
    movq    %r14, %rax
    imulq   %r8, %rax
    leaq    (%r10,%rax,8), %rcx    # B + i*n*8

    # Inner dot product loop
    xorl    %esi, %esi         # j = 0
    pxor    %xmm0, %xmm0       # acc0
    pxor    %xmm1, %xmm1       # acc1 (for odd)

    movq    %r14, %rdx
    shrq    $1, %rdx           # n/2 pair iterations
.Lp2_inner:
    testq   %rdx, %rdx
    jz      .Lp2_odd
    movapd  (%rcx,%rsi,8), %xmm2
    movapd  (%r12,%rsi,8), %xmm3
    mulpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0
    addq    $16, %rsi
    decq    %rdx
    jmp     .Lp2_inner
.Lp2_odd:
    movq    %r14, %rax
    andq    $1, %rax
    jz      .Lp2_combine
    movsd   (%rcx,%rsi,8), %xmm2
    movsd   (%r12,%rsi,8), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
.Lp2_combine:
    movapd  %xmm0, %xmm2
    shufpd  $0x1, %xmm0, %xmm0   # xmm0 = [xmm0[0], xmm0[0]]
    addsd   %xmm2, %xmm0         # xmm0[0] = sum of pair contributions
    addsd   %xmm1, %xmm0         # Add odd contribution
    # xmm0 = dot(B_row_i, x)
    # Compute: y[i] = alpha * tmp[i] + beta * xmm0
    mulsd   %xmm5, %xmm0       # beta * (B*x)_i
    movsd   (%r11,%r8,8), %xmm2  # tmp[i]
    mulsd   %xmm4, %xmm2       # alpha * tmp[i]
    addsd   %xmm0, %xmm2       # alpha*tmp[i] + beta*(B*x)_i
    movsd   %xmm2, (%r13,%r8,8)  # y[i]

    incq    %r8
    jmp     .Lp2_outer_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r11
    popq    %r10
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size gesummv, .-gesummv
