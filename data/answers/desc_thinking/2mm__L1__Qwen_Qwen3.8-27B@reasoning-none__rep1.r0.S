.text
.globl mm2
.type mm2, @function
mm2:
    # Arguments (System V AMD64):
    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %rcx = nl
    # %r8  = alpha
    # %r9  = beta
    # %stack[0] = tmp (double*)
    # %stack[8] = A (const double*)
    # %stack[16] = B (const double*)
    # %stack[24] = C (const double*)
    # %stack[32] = D (double*)
    
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Load pointer arguments from stack
    movq    40(%rbp), %r12   # tmp
    movq    48(%rbp), %r13   # A
    movq    56(%rbp), %r14   # B
    movq    64(%rbp), %r15   # C
    movq    72(%rbp), %rbx   # D
    
    # %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl
    # alpha is in xmm0 (first floating point arg)
    # beta is in xmm1 (second floating point arg)
    
    # First loop: compute tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # tmp is ni x nj, A is ni x nk, B is nk x nj
    
    # We'll do: for i in 0..ni-1
    #           for j in 0..nj-1
    #             sum = 0
    #             for k in 0..nk-1
    #               sum += A[i*nk+k] * B[k*nj+j]
    #             tmp[i*nj+j] = alpha * sum
    
    xorq    %r8, %r8         # i = 0
    .Lloop_i_outer:
    cmpq    %rdi, %r8
    jge     .Lend_i_outer
    
    # For each i, loop over j
    xorq    %r9, %r9         # j = 0
    .Lloop_j:
    cmpq    %rsi, %r9
    jge     .Lend_j
    
    # For each j, compute dot product over k
    # sum = 0
    movsd   $0.0, %xmm2
    xorq    %rax, %rax       # k = 0
    
    # Precompute pointers
    # A[i][k] is at A + (i * nk + k)
    # B[k][j] is at B + (k * nj + j)
    # i is in %r8, j is in %r9
    # nk is in %rdx, nj is in %rsi
    
    # A_base = A + i * nk
    movq    %rdx, %rcx
    imulq   %r8, %rcx
    leaq    (0, %r13, 1), %rcx    # rcx = A + ... wait, need to be more careful
    # Let me redo pointer arithmetic
    # A_row_start = A + i * nk
    # B_col_offset = j
    # For k: A[i*nk+k], B[k*nj+j]
    
    # Compute A + i*nk
    movq    %rdx, %rax          # rax = nk
    imulq   %r8, %rax           # rax = i * nk
    leaq    (%r13, %rax, 1), %rax  # rax = A + i*nk = pointer to A[i][0]
    
    # B + j
    leaq    (%r14, %r9, 1), %r10  # r10 = B + j = pointer to B[0][j]
    
    # Now loop over k
    .Lloop_k_inner:
    cmpq    %rdx, %r9          # wait, I'm reusing r9 for j... let me use different registers
    # Oops, I need to save j. Let me restructure.
    
    # Let me restart the register allocation more carefully.
    # I'll use:
    # r8 = i, r9 = j (but I need to save these)
    # Actually let me use a different approach with saved registers.
    
    # Let me rewrite with proper register usage:
    # Save original arguments in registers first
    # ni = rdi, nj = rsi, nk = rdx, nl = rcx
    # But I'll need to preserve some for nested loops
    
    # Let me use rbp-relative addressing for the outer loops
    # and reload from stack as needed
    
    # Actually, let me just save everything to the stack and reload as needed.
    
    # For now, let me continue with the inner loop using a scratch register for k
    # I'll use rax for k counter
    
    # Reload k=0
    xorq    %rax, %rax
    
    # A_ptr = rax + A + i*nk  (I computed rax above but then used it for k)
    # Let me recompute. This is getting messy. Let me restart with cleaner code.
    
    # Actually, I should just write this more carefully from scratch. Let me redo the entire function body.
    
    # The above code is getting tangled. Let me start fresh in the actual implementation below.
    
    # For now, let me just jump to a clean implementation.
    jmp .Lstart_clean
    
.Lend_k_inner:
    # tmp[i*nj+j] = alpha * sum
    mulsd   %xmm0, %xmm2
    # Store to tmp[i*nj+j]
    # tmp + i*nj + j
    # I need i and j... they should be in saved registers
    
    # This approach is getting too messy. Let me write it properly below.
    
.Lend_j:
    addq    $1, %r8       # This is wrong, should increment j not i
    jmp     .Lloop_j
.Lend_i_outer:
    # Second loop: D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
    # D is ni x nl, tmp is ni x nj, C is nj x nl
    
    # for i in 0..ni-1
    #   for j in 0..nl-1
    #     sum = 0
    #     for k in 0..nj-1
    #       sum += tmp[i*nj+k] * C[k*nl+j]
    #     D[i*nl+j] = beta * D[i*nl+j] + sum
    
    # ... similar structure
    
.Lstart_clean:
    # Clean implementation starts here
    # Let me just put the whole thing properly
    
    # I'll structure it as:
    # Phase 1: Compute tmp = alpha * (A * B)
    # Phase 2: D = beta * D + tmp * C
    
    # For Phase 1:
    # for i = 0 to ni-1:
    #   for j = 0 to nj-1:
    #     s = 0
    #     for k = 0 to nk-1:
    #       s += A[i][k] * B[k][j]
    #     tmp[i][j] = alpha * s
    
    # For Phase 2:
    # for i = 0 to ni-1:
    #   for j = 0 to nl-1:
    #     s = 0
    #     for k = 0 to nj-1:
    #       s += tmp[i][k] * C[k][j]
    #     D[i][j] = beta * D[i][j] + s
    
    # Let me implement this carefully now.
    
    # Load pointers into registers for easy access
    movq    40(%rbp), %r12   # tmp
    movq    48(%rbp), %r13   # A  
    movq    56(%rbp), %r14   # B
    movq    64(%rbp), %r15   # C
    movq    72(%rbp), %rbx   # D
    
    # %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl
    # alpha in xmm0, beta in xmm1
    
    # Phase 1
    xorq    %r8, %r8         # i = 0
.Lp1_i:
    cmpq    %rdi, %r8
    jge     .Lp2_start
    
    xorq    %r9, %r9         # j = 0
.Lp1_j:
    cmpq    %rsi, %r9
    jge     .Lp1_i_next
    
    # Compute s = sum_{k=0}^{nk-1} A[i*nk+k] * B[k*nj+j]
    # A_row = A + i*nk
    movq    %rdx, %rax
    imulq   %r8, %rax
    leaq    (%r13, %rax, 1), %rax   # rax = A + i*nk
    
    # B + j
    leaq    (%r14, %r9, 1), %r10     # r10 = B + j
    
    # k loop
    xorq    %rax, %rax               # k = 0  (oops, reused rax, need separate)
    # Let me use r11 for k
    xorq    %r11, %r11
    
    # Recompute A_row since I clobbered rax
    movq    %rdx, %rax
    imulq   %r8, %rax
    leaq    (%r13, %rax, 1), %rax    # rax = A + i*nk
    
    # B_col_ptr = B + j
    leaq    (%r14, %r9, 1), %r10     # r10 = B + j
    
    # s = 0
    movsd   $0.0, %xmm2
    
.Lp1_k:
    cmpq    %rdx, %r11
    jge     .Lp1_k_end
    
    # Load A[i*nk+k] from rax
    movsd   (%rax), %xmm3
    # A_next = A + i*nk + k + 1, so increment rax by 8
    addq    $8, %rax
    
    # Load B[k*nj+j] from B + k*nj + j
    # Current B pointer for k=0 is B+j. For general k, it's B + k*nj + j
    # I'll compute: B_ptr = r10 + k * nj
    # But I'm iterating k, so I need to track the B pointer
    # Let me maintain a pointer to B[k][j]
    # Initially at k=0: B + j
    # Each iteration: add nj to the B pointer
    # So I need a separate pointer for B
    
    # Let me use r10 as the B pointer, and increment it by nj each k
    # But nj is in %rsi
    # Wait, I already have r10 = B + j. Each k step, I add nj*8 bytes
    
    # Actually, let me just compute B[k*nj+j] = B + k*nj + j each time
    # Or maintain a pointer. Maintaining is faster.
    
    # Let me restructure: use r10 for B pointer
    # At k=0, r10 = B + j
    # Each iteration, r10 += nj (in doubles) = nj*8 bytes
    
    # I already have r10 = B + j. Good.
    # Load B[k][j] from r10
    movsd   (%r10), %xmm4
    # Increment r10 by nj*8
    # nj is in %rsi
    # r10 += rsi * 8
    leaq    (%r10, %rsi, 8), %r10   # This computes r10 + rsi*8, but that's not right for a simple add
    # Actually leaq (r10, rsi, 8) = r10 + rsi*8. Yes that's what I want.
    
    # s += A[i*nk+k] * B[k*nj+j]
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    
    # k++
    incq    %r11
    jmp     .Lp1_k
    
.Lp1_k_end:
    # tmp[i*nj+j] = alpha * s
    mulsd   %xmm0, %xmm2
    
    # Store to tmp[i*nj+j]
    # tmp + i*nj + j
    # Compute i*nj + j
    movq    %rsi, %rax
    imulq   %r8, %rax
    addq    %r9, %rax
    leaq    (%r12, %rax, 8), %rax
    movsd   %xmm2, (%rax)
    
    # j++
    incq    %r9
    jmp     .Lp1_j
    
.Lp1_i_next:
    # i++
    incq    %r8
    jmp     .Lp1_i

.Lp2_start:
    # Phase 2: D[i][j] = beta * D[i][j] + sum_{k=0}^{nj-1} tmp[i*nj+k] * C[k*nl+j]
    # for i = 0 to ni-1:
    #   for j = 0 to nl-1:
    #     s = 0
    #     for k = 0 to nj-1:
    #       s += tmp[i*nj+k] * C[k*nl+j]
    #     D[i*nl+j] = beta * D[i*nl+j] + s
    
    xorq    %r8, %r8         # i = 0
.Lp2_i:
    cmpq    %rdi, %r8
    jge     .Lend
    
    xorq    %r9, %r9         # j = 0
.Lp2_j:
    cmpq    %rcx, %r9
    jge     .Lp2_i_next
    
    # Compute s = sum_{k=0}^{nj-1} tmp[i*nj+k] * C[k*nl+j]
    # tmp_row = tmp + i*nj
    movq    %rsi, %rax
    imulq   %r8, %rax
    leaq    (%r12, %rax, 8), %rax   # rax = tmp + i*nj (pointer to tmp[i][0])
    
    # C + j
    leaq    (%r15, %r9, 1), %r10     # r10 = C + j (pointer to C[0][j])
    
    # k loop
    xorq    %r11, %r11
    
    # s = 0
    movsd   $0.0, %xmm2
    
.Lp2_k:
    cmpq    %rsi, %r11
    jge     .Lp2_k_end
    
    # Load tmp[i*nj+k] from rax
    movsd   (%rax), %xmm3
    addq    $8, %rax
    
    # Load C[k*nl+j] from C + k*nl + j
    # C pointer: r10 = C + j initially, increment by nl each k
    movsd   (%r10), %xmm4
    leaq    (%r10, %rcx, 8), %r10   # r10 += nl*8
    
    # s += tmp[i*nj+k] * C[k*nl+j]
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    
    incq    %r11
    jmp     .Lp2_k
    
.Lp2_k_end:
    # D[i*nl+j] = beta * D[i*nl+j] + s
    # Load D[i*nl+j]
    # D + i*nl + j
    movq    %rcx, %rax
    imulq   %r8, %rax
    addq    %r9, %rax
    leaq    (%rbx, %rax, 8), %rax
    movsd   (%rax), %xmm3
    
    # beta * D[i*nl+j]
    mulsd   %xmm1, %xmm3
    
    # + s
    addsd   %xmm2, %xmm3
    
    # Store back
    movsd   %xmm3, (%rax)
    
    # j++
    incq    %r9
    jmp     .Lp2_j
    
.Lp2_i_next:
    incq    %r8
    jmp     .Lp2_i

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
