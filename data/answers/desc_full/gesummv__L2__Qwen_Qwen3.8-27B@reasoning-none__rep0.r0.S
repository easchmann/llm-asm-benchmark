    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # System V AMD64 ABI:
    # rdi = n
    # rsi = alpha
    # rdx = beta
    # rcx = A
    # r8  = B
    # r9  = tmp
    # [rsp+8]  = x
    # [rsp+16] = y

    movq    8(%rsp), %r12      # x
    movq    16(%rsp), %r13     # y
    movq    %rdi, %r14         # n

    # Load alpha and beta into XMM registers
    movsd   %rsi, %xmm0        # alpha
    movsd   %rdx, %xmm1        # beta

    # Zero out tmp vector
    movq    %r14, %rcx         # count
    xorl    %esi, %esi         # index
.Lzero_loop:
    movapd  %xmm0, (%r9,%rsi,8)   # wait, xmm0 has alpha, we need zero
    # Actually let's just use xorpd
    # Let me redo: use a separate zero
    # Let me restructure

    # Let me start over with a cleaner approach

    # Actually, let me rewrite the whole thing properly

    # We need to:
    # 1. Compute tmp = A * x
    # 2. Compute y = alpha * tmp + beta * B * x
    #    But we can't compute B*x into tmp since we need tmp for A*x.
    #    We can compute y = beta * B * x first, then add alpha * A * x.
    #    Or compute A*x into tmp, then for each row of B, compute dot(B_row, x) and accumulate into y.
    #    
    # Approach:
    # Phase 1: Compute tmp[i] = dot(A_row_i, x) for i = 0..n-1
    # Phase 2: For each i, compute y[i] = alpha * tmp[i] + beta * dot(B_row_i, x)

    # Let me restart cleanly.

    movq    8(%rsp), %r12      # x
    movq    16(%rsp), %r13     # y
    movq    %rdi, %r14         # n

    # Phase 1: tmp[i] = sum_j A[i*n+j] * x[j]
    xorl    %r8d, %r8d         # row index i
.Lphase1_outer:
    cmpq    %r8, %r14
    jge     .Lphase2_start

    # Compute dot product of A row r8 with x
    movq    %r14, %r9          # n for inner loop
    xorl    %ecx, %ecx         # column index j
    pxor    %xmm0, %xmm0       # accumulator = 0
    pxor    %xmm1, %xmm1       # second accumulator (to process 2 at a time)
    # We'll process 2 doubles per iteration
    movq    %r9, %rdx
    shrq    $1, %rdx           # n/2
    # Pointer to A[i*n]
    leaq    (%rcx,%r8,8), %rdx  # wait, rcx is A pointer
    # Actually let me use a separate register for A base
    movq    %rcx, %r10         # A pointer (but rcx was overwritten... let me save it)
    
    # Let me be more careful with registers.
    # At entry:
    # rdi=n, rsi=alpha, rdx=beta, rcx=A, r8=B, r9=tmp
    # Let me save what I need.

    # OK let me completely restart with proper register allocation.

    jmp .Lstart

.Lphase2_start:
    # Phase 2: y[i] = alpha * tmp[i] + beta * dot(B_row_i, x)
    xorl    %r8d, %r8d         # row index i
.Lphase2_outer:
    cmpq    %r8, %r14
    jge     .Ldone

    # Compute dot product of B row r8 with x
    movq    %r14, %r9          # n
    xorl    %ecx, %ecx
    pxor    %xmm0, %xmm0
    pxor    %xmm1, %xmm1
    movq    %r10, %r11         # B base (need to have saved B)
    # B + i*n
    leaq    (%r11,%r8,8), %r11
    # Process pairs
    movq    %r9, %rdx
    shrq    $1, %rdx
    xorl    %esi, %esi
.Lphase2_inner:
    cmpq    %r14, %rsi        # j >= n? No, we're using rsi as 2*j
    jge     .Lphase2_odd
    movapd  (%r11,%rsi,8), %xmm2   # B[i*n + j], B[i*n + j+1]
    movapd  (%r12,%rsi,8), %xmm3   # x[j], x[j+1]
    mulpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0
    addq    $16, %rsi
    decq    %rdx
    jnz     .Lphase2_inner
    # Check if odd
    movq    %r14, %rax
    andq    $1, %rax
    jz      .Lphase2_reduce
.Lphase2_odd:
    movsd   (%r11,%rsi,8), %xmm2
    movsd   (%r12,%rsi,8), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
.Lphase2_reduce:
    # Combine xmm0 and xmm1
    movhi_sd %xmm0, %xmm1
    addsd   %xmm1, %xmm0
    # Now xmm0 = dot(B_row_i, x)
    # y[i] = alpha * tmp[i] + beta * xmm0
    # Load alpha, beta, tmp[i]
    # We need alpha and beta. They were in original rsi and rdx.
    # Let me have saved them.

    # This is getting messy. Let me rewrite the whole file from scratch with proper planning.

    ret

.Ldone:
    ret

.Lstart:
    # This is my actual start. Let me write it all fresh below.
    nop
    nop
    ret

# Let me just write the complete clean version:

    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # Args:
    # rdi = n
    # rsi = alpha (double)
    # rdx = beta  (double)
    # rcx = A (ptr)
    # r8  = B (ptr)
    # r9  = tmp (ptr)
    # [rsp+8]  = x (ptr)
    # [rsp+16] = y (ptr)

    # Save volatile regs and set up
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    pushq   %r10
    pushq   %r11
    movq    %rsp, %rbp

    # Load pointers
    movq    32(%rsp), %r12     # x  (after 7 pushes, original [rsp+8] is now at [rsp+8+56] = [rsp+64]? Let me count)
    # After 7 pushes, rsp decreased by 56.
    # Original [rsp+8] = x is now at [rsp+8+56] = [rsp+64]
    # Original [rsp+16] = y is now at [rsp+16+56] = [rsp+72]
    movq    64(%rsp), %r12     # x
    movq    72(%rsp), %r13     # y

    movq    %rdi, %r14         # n
    movq    %rcx, %rbx         # A
    movq    %r8, %r10          # B
    movq    %r9, %r11          # tmp

    # Load alpha and beta
    movsd   %rsi, %xmm4        # alpha
    movsd   %rdx, %xmm5        # beta

    # Phase 1: tmp[i] = dot(A_row_i, x) for i = 0..n-1
    xorl    %r8d, %r8d         # i
.Lp1_outer:
    cmpq    %r8, %r14
    jge     .Lp2_outer

    # Compute dot(A + i*n, x, n)
    leaq    (%rbx,%r8,8), %r9  # r9 = A + i*n (temporary, overwriting tmp ptr which is in r11)
    # Wait, r9 was tmp. But we saved tmp in r11. So we can reuse r9.
    # Actually let me use a different register. Let me use %rcx for row pointer.
    leaq    (%rbx,%r8,8), %rcx  # A + i*n

    xorl    %ecx, %ecx         # j = 0
    pxor    %xmm0, %xmm0       # acc0
    pxor    %xmm1, %xmm1       # acc1 (for odd)

    # Process 2 elements at a time
    movq    %r14, %rdx
    shrq    $1, %rdx           # n/2 iterations for pairs
    xorl    %esi, %esi         # 2*j index
.Lp1_inner:
    cmpq    %r14, %rsi
    jge     .Lp1_odd
    movapd  (%rcx,%rsi,8), %xmm2
    movapd  (%r12,%rsi,8), %xmm3
    mulpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0
    addq    $16, %rsi
    decq    %rdx
    jnz     .Lp1_inner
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
    movhi_sd %xmm0, %xmm1
    addsd   %xmm1, %xmm0
    # Store to tmp[i]
    movsd   %xmm0, (%r11,%r8,8)

    incq    %r8
    jmp     .Lp1_outer

.Lp2_outer:
    # Phase 2: y[i] = alpha * tmp[i] + beta * dot(B_row_i, x)
    xorl    %r8d, %r8d         # i
.Lp2_outer_loop:
    cmpq    %r8, %r14
    jge     .Ldone

    # Compute dot(B + i*n, x, n)
    leaq    (%r10,%r8,8), %rcx  # B + i*n

    xorl    %ecx, %ecx
    pxor    %xmm0, %xmm0
    pxor    %xmm1, %xmm1

    movq    %r14, %rdx
    shrq    $1, %rdx
    xorl    %esi, %esi
.Lp2_inner:
    cmpq    %r14, %rsi
    jge     .Lp2_odd
    movapd  (%rcx,%rsi,8), %xmm2
    movapd  (%r12,%rsi,8), %xmm3
    mulpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0
    addq    $16, %rsi
    decq    %rdx
    jnz     .Lp2_inner
.Lp2_odd:
    movq    %r14, %rax
    andq    $1, %rax
    jz      .Lp2_combine
    movsd   (%rcx,%rsi,8), %xmm2
    movsd   (%r12,%rsi,8), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
.Lp2_combine:
    movhi_sd %xmm0, %xmm1
    addsd   %xmm1, %xmm0
    # xmm0 = dot(B_row_i, x)
    # Compute: beta * xmm0 + alpha * tmp[i]
    mulsd   %xmm5, %xmm0       # beta * (B*x)_i
    movsd   (%r11,%r8,8), %xmm2  # tmp[i]
    mulsd   %xmm4, %xmm2       # alpha * tmp[i]
    addsd   %xmm0, %xmm2       # alpha*tmp[i] + beta*(B*x)_i
    movsd   %xmm2, (%r13,%r8,8)  # y[i]

    incq    %r8
    jmp     .Lp2_outer_loop

.Ldone:
    # Restore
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
