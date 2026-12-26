.globl mm2
.text

mm2:
    # Save callee-saved registers
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    subq $8, %rsp
    
    # At this point, stack is:
    # 0(%rsp) = padding
    # 8(%rsp) = original save area space (6 registers * 8 bytes = 48 bytes)
    # So original stack args are at:
    # B: 8 + 48 = 56(%rsp)  -> actually 8(%rsp) + 48 = 56
    # Let me recalculate more carefully
    
    # Original stack before pushes:
    # 0(%rsp) = return address
    # 8(%rsp) = B
    # 16(%rsp) = C  
    # 24(%rsp) = D
    
    # After 6 pushes (48 bytes) and subq $8 (8 bytes), total 56 bytes shifted
    # So:
    # B: 8+56 = 64(%rsp)
    # C: 16+56 = 72(%rsp)
    # D: 24+56 = 80(%rsp)
    
    movq %rdi, %r12    # ni
    movq %rsi, %r13    # nj
    movq %rdx, %r14    # nk
    movq %rcx, %r15    # nl
    
    movq 64(%rsp), %rbx  # B
    movq 72(%rsp), %rbp  # C
    movq 80(%rsp), %r10  # D
    
    # Broadcast alpha and beta to xmm registers
    vbroadcastsd %xmm0, %xmm0
    vbroadcastsd %xmm1, %xmm1
    
    # First phase: compute tmp = alpha * A * B
    xor %r11, %r11     # i = 0
.L1_outer:
    cmp %r12, %r11
    jge .L1_done
    
    xor %r8d, %r8d     # j = 0
    
.L1_inner:
    cmp %r13, %r8
    jge .L1_next_i
    
    # Compute tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    vxorpd %xmm2, %xmm2, %xmm2  # accumulator
    xor %r9d, %r9d     # k = 0
    
.L1_k_loop:
    cmp %r14, %r9
    jge .L1_sum_done
    
    # Load A[i][k]
    mov %r11, %rcx
    imul %r14, %rcx
    add %r9, %rcx
    movsd (%r9, %rcx, 8), %xmm3  # A[i][k] - wait, this is wrong indexing

    # Correct indexing: A is at %r9 (but r9 is being used as k counter!)
    # Let me use different registers
    
    # Actually, I have a problem: r9 holds A, but I'm using it as k counter
    # Let me use different registers
    
    # Redo the whole thing with proper register allocation:
    
    # r8 = B (but I'm using r8 as j counter)
    # r9 = A (but I'm using r9 as k counter)
    
    # This is a mess. Let me rewrite completely with proper register use.
    
    # Save original pointers to stack
    movq %r8, 0(%rsp)     # Save tmp
    movq %r9, 8(%rsp)     # Save A
    
    # Reload arguments properly
    movq 64(%rsp), %rbx   # B
    movq 72(%rsp), %rbp   # C
    movq 80(%rsp), %r10   # D
    
    # Use:
    # r12 = ni, r13 = nj, r14 = nk, r15 = nl
    # rbx = B, rbp = C, r10 = D
    # stack: 0(%rsp) = tmp, 8(%rsp) = A, 16(%rsp) = alignment
    
    # Let me redo from scratch with proper register allocation
    movq %r12, %r12      # ni
    movq %r13, %r13      # nj
    movq %r14, %r14      # nk
    movq %r15, %r15      # nl
    
    # First phase: tmp = alpha * A * B
    xor %r11, %r11       # i = 0
.L1_outer_phase1:
    cmp %r12, %r11
    jge .L1_done_phase1
    
    xor %r8d, %r8d       # j = 0
.L1_inner_phase1:
    cmp %r13, %r8
    jge .L1_next_i_phase1
    
    # Compute tmp[i][j]
    vxorpd %xmm2, %xmm2, %xmm2
    xor %r9d, %r9d       # k = 0
.L1_k_loop_phase1:
    cmp %r14, %r9
    jge .L1_sum_done_phase1
    
    # tmp[i][j] += A[i][k] * B[k][j]
    # A[i][k]: row i, col k, nk columns
    mov %r11, %rcx
    imul %r14, %rcx      # i*nk
    add %r9, %rcx        # i*nk + k
    movq 8(%rsp), %rax   # A pointer
    movsd (%rax, %rcx, 8), %xmm3
    
    # B[k][j]: row k, col j, nj columns
    mov %r9, %rcx
    imul %r13, %rcx      # k*nj
    add %r8, %rcx        # k*nj + j
    movsd (%rbx, %rcx, 8), %xmm4
    
    vmulsd %xmm3, %xmm4, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    
    inc %r9
    jmp .L1_k_loop_phase1
    
.L1_sum_done_phase1:
    vmulsd %xmm0, %xmm2, %xmm2   # alpha * sum
    mov %r11, %rcx
    imul %r13, %rcx
    add %r8, %rcx
    movq 0(%rsp), %rax
    movsd %xmm2, (%rax, %rcx, 8)
    
    inc %r8
    jmp .L1_inner_phase1
    
.L1_next_i_phase1:
    inc %r11
    jmp .L1_outer_phase1
    
.L1_done_phase1:

    # Second phase: D = beta * D + tmp * C
    xor %r11, %r11       # i = 0
.L2_outer:
    cmp %r12, %r11
    jge .L2_done
    
    xor %r8d, %r8d       # j = 0
.L2_inner:
    cmp %r15, %r8
    jge .L2_next_i
    
    vxorpd %xmm2, %xmm2, %xmm2
    xor %r9d, %r9d       # k = 0
.L2_k_loop:
    cmp %r13, %r9
    jge .L2_sum_done
    
    # tmp[i][k]
    mov %r11, %rcx
    imul %r13, %rcx
    add %r9, %rcx
    movq 0(%rsp), %rax
    movsd (%rax, %rcx, 8), %xmm3
    
    # C[k][j]
    mov %r9, %rcx
    imul %r15, %rcx
    add %r8, %rcx
    movsd (%rbp, %rcx, 8), %xmm4
    
    vmulsd %xmm3, %xmm4, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    
    inc %r9
    jmp .L2_k_loop
    
.L2_sum_done:
    # D[i][j] = beta * D[i][j] + sum
    mov %r11, %rcx
    imul %r15, %rcx
    add %r8, %rcx
    movsd (%r10, %rcx, 8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    movsd %xmm2, (%r10, %rcx, 8)
    
    inc %r8
    jmp .L2_inner
    
.L2_next_i:
    inc %r11
    jmp .L2_outer
    
.L2_done:

    addq $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
