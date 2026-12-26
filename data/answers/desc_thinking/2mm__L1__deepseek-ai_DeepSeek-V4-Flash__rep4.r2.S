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

    # Stack layout after pushes and sub:
    # 0(%rsp) = padding
    # 8(%rsp) = 48 bytes of saved registers
    # Original stack args (before pushes):
    #   return addr at 0, then B at 8, C at 16, D at 24
    # After 48 bytes of pushes + 8 bytes sub = 56 bytes offset
    # B: 8+56 = 64(%rsp), C: 16+56 = 72(%rsp), D: 24+56 = 80(%rsp)

    movq %rdi, %r12    # ni
    movq %rsi, %r13    # nj
    movq %rdx, %r14    # nk
    movq %rcx, %r15    # nl

    movq 64(%rsp), %rbx  # B
    movq 72(%rsp), %rbp  # C
    movq 80(%rsp), %r10  # D

    # Save tmp pointer - we need to place it on stack since we only have 6 callee-saved regs
    # Use stack slot 0 for tmp, but we have subq $8 only. Let's use r11 as tmp for now, but
    # we need it for loops. Actually, we'll save tmp on stack at 0(%rsp) since we have padding.
    # r11 will hold tmp pointer, but we'll reload it as needed.
    # Actually, we need to pass tmp as the 6th argument (on stack at 40(%rsp) originally).
    # After 56 bytes offset: tmp = 40+56 = 96(%rsp)
    movq 96(%rsp), %r11  # tmp

    # First phase: compute tmp = alpha * A * B
    xor %r8d, %r8d       # i = 0 (use r8 as i counter for phase 1)
.L1_outer:
    cmp %r12, %r8
    jge .L1_done

    xor %r9d, %r9d       # j = 0
.L1_inner:
    cmp %r13, %r9
    jge .L1_next_i

    # Compute tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    vxorpd %xmm2, %xmm2, %xmm2  # accumulator (double)
    xor %r10d, %r10d     # k = 0 (use r10 as k counter, but we need D pointer - we'll save it)

    # Save D pointer in a callee-saved reg - we have rbx, rbp used for B,C; r12-r15 used for sizes
    # Let's use stack for D pointer. Store it in the padding slot (8(%rsp) ? No, that's occupied)
    # Actually, we have subq $8, so 0(%rsp) is free. Store D there.
    movq %r10, 0(%rsp)   # save D pointer

.L1_k_loop:
    cmp %r14, %r10
    jge .L1_sum_done

    # A[i][k] : index = i*nk + k
    mov %r8, %rax
    imul %r14, %rax
    add %r10, %rax
    # A is 7th argument, at 16(%rsp) before pushes? Actually, A is 5th arg in registers.
    # Wait, arguments: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=alpha, r9=beta, then stack: tmp, A, B, C, D
    # A is 8th arg, at 4*8=32(%rsp) before pushes? No, after 6 args in regs, stack starts at 0(%rsp) for tmp.
    # Let's recompute: 
    # Original stack before pushes: return addr at 0, tmp at 8, A at 16, B at 24, C at 32, D at 40
    # After 48+8=56 offset: tmp=64, A=72, B=80, C=88, D=96
    # We already have B at 64(%rsp) - that's wrong! We need to fix offsets.
    # Let me re-do the stack offsets carefully.

    # Original stack on entry (after call):
    # 0(%rsp) = return address
    # 8(%rsp) = tmp (6th argument)
    # 16(%rsp) = A (7th argument)
    # 24(%rsp) = B (8th argument)
    # 32(%rsp) = C (9th argument)
    # 40(%rsp) = D (10th argument)

    # After 6 pushes (48 bytes) and subq $8, total offset = 56
    # tmp: 8+56 = 64(%rsp)
    # A: 16+56 = 72(%rsp)
    # B: 24+56 = 80(%rsp)
    # C: 32+56 = 88(%rsp)
    # D: 40+56 = 96(%rsp)

    # OK, let's reload pointers properly.
    movq 80(%rsp), %rbx  # B
    movq 88(%rsp), %rbp  # C
    movq 96(%rsp), %rax  # D (temporarily)
    movq %rax, 0(%rsp)   # save D on stack

    # We'll use r11 as pointer to A (temporarily), but r11 holds tmp. We'll save tmp.
    movq %r11, 8(%rsp)   # save tmp pointer (but 8(%rsp) is offset for tmp? Actually 8(%rsp) is now tmp)
    # No, 8(%rsp) is part of our subq allocation; we have 8 bytes. We can only store one value.
    # Let's simplify: use callee-saved for pointers.
    # We have: r12=ni, r13=nj, r14=nk, r15=nl, rbx=B, rbp=C. Need A, D, tmp.
    # Use r12 as permanent ni, r13 as nj, r14 as nk, r15 as nl. 
    # Done: rbx=B, rbp=C. Still need A, D, tmp.
    # Can use r11 for A (but r11 is tmp arg), r10 for D, r9 for tmp? But r9 is used as j loop.
    # Let's abandon this and rewrite with clear approach.

    # Clear approach: use stack for all pointers we need to save. We have 8 bytes from subq.
    # Actually, let's allocate more stack space. Change subq to $64.

    # Let me rewrite the whole function cleanly here.
    
    # Actually, the main issue is the vbroadcastsd error. Let me fix that and keep the rest simple.

    # Correct approach: Don't broadcast alpha/beta. Use them as scalars.
    # For the dot product, we'll multiply by alpha at the end, and by beta at the end.

    # Let me rewrite the function from scratch with correct register allocation.

    # New plan:
    # Callee-saved:
    #   rbx = B pointer
    #   rbp = C pointer  
    #   r12 = ni
    #   r13 = nj
    #   r14 = nk
    #   r15 = nl
    # We need A, D, tmp pointers. We can use:
    #   rsi (after saving) for A? No, rsi is callee-saved? No, rsi is caller-saved.
    #   We'll push these onto stack.

    # Let me do it properly:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    subq $24, %rsp   # allocate 24 bytes: 0=tmp, 8=A, 16=D

    # Now stack offsets (after pushes and sub):
    # 0(%rsp) = tmp
    # 8(%rsp) = A
    # 16(%rsp) = D
    # 24(%rsp) = padding (to align? we don't need alignment for these)
    # Then 48 bytes of saved regs, then original stack.
    # Original args: return addr at 0, tmp at 8, A at 16, B at 24, C at 32, D at 40
    # Offset = 24 (sub) + 48 (pushes) = 72
    # So: B = 24+72 = 96(%rsp), C = 32+72 = 104(%rsp), D = 40+72 = 112(%rsp)
    # tmp = 8+72 = 80(%rsp), A = 16+72 = 88(%rsp)

    movq %rdi, %r12    # ni
    movq %rsi, %r13    # nj
    movq %rdx, %r14    # nk
    movq %rcx, %r15    # nl

    movq 96(%rsp), %rbx  # B
    movq 104(%rsp), %rbp # C
    movq 112(%rsp), %rax # D
    movq %rax, 16(%rsp)  # save D
    movq 88(%rsp), %rax  # A
    movq %rax, 8(%rsp)   # save A
    movq 80(%rsp), %rax  # tmp
    movq %rax, 0(%rsp)   # save tmp

    # First phase: tmp = alpha * A * B
    xor %r8d, %r8d     # i = 0
.L1_outer:
    cmp %r12, %r8
    jge .L1_done

    xor %r9d, %r9d     # j = 0
.L1_inner:
    cmp %r13, %r9
    jge .L1_next_i

    vxorpd %xmm2, %xmm2, %xmm2  # accumulator
    xor %r10d, %r10d   # k = 0
.L1_k_loop:
    cmp %r14, %r10
    jge .L1_sum_done

    # A[i][k]
    mov %r8, %rax
    imul %r14, %rax
    add %r10, %rax
    movq 8(%rsp), %rcx  # A pointer
    movsd (%rcx, %rax, 8), %xmm3

    # B[k][j]
    mov %r10, %rax
    imul %r13, %rax
    add %r9, %rax
    movsd (%rbx, %rax, 8), %xmm4

    vmulsd %xmm3, %xmm4, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2

    inc %r10
    jmp .L1_k_loop

.L1_sum_done:
    # multiply by alpha (xmm0 is double)
    vmulsd %xmm0, %xmm2, %xmm2
    # store to tmp[i][j]
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    movq 0(%rsp), %rcx
    movsd %xmm2, (%rcx, %rax, 8)

    inc %r9
    jmp .L1_inner

.L1_next_i:
    inc %r8
    jmp .L1_outer

.L1_done:

    # Second phase: D = beta * D + tmp * C
    xor %r8d, %r8d     # i = 0
.L2_outer:
    cmp %r12, %r8
    jge .L2_done

    xor %r9d, %r9d     # j = 0
.L2_inner:
    cmp %r15, %r9
    jge .L2_next_i

    vxorpd %xmm2, %xmm2, %xmm2  # accumulator
    xor %r10d, %r10d   # k = 0
.L2_k_loop:
    cmp %r13, %r10
    jge .L2_sum_done

    # tmp[i][k]
    mov %r8, %rax
    imul %r13, %rax
    add %r10, %rax
    movq 0(%rsp), %rcx
    movsd (%rcx, %rax, 8), %xmm3

    # C[k][j]
    mov %r10, %rax
    imul %r15, %rax
    add %r9, %rax
    movsd (%rbp, %rax, 8), %xmm4

    vmulsd %xmm3, %xmm4, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2

    inc %r10
    jmp .L2_k_loop

.L2_sum_done:
    # D[i][j] = beta * D[i][j] + sum
    mov %r8, %rax
    imul %r15, %rax
    add %r9, %rax
    movq 16(%rsp), %rcx  # D pointer
    movsd (%rcx, %rax, 8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    movsd %xmm2, (%rcx, %rax, 8)

    inc %r9
    jmp .L2_inner

.L2_next_i:
    inc %r8
    jmp .L2_outer

.L2_done:

    # Restore stack and return
    addq $24, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
