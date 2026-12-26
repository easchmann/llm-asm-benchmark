    .globl mm3
    .type mm3, @function

mm3:
    # Arguments (System V x86-64):
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # rcx = nl
    # r8  = nm
    # r9  = E
    # [rsp+8*0] = A
    # [rsp+8*1] = B
    # [rsp+8*2] = F
    # [rsp+8*3] = C
    # [rsp+8*4] = D
    # [rsp+8*5] = G

    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $16, %rsp
    movq %rsp, %rbp

    # Load pointers from stack
    movq 8(%rbp), %r12    # A
    movq 16(%rbp), %r13   # B
    movq 24(%rbp), %r14   # F
    movq 32(%rbp), %r15   # C
    movq 40(%rbp), %r11   # D
    movq 48(%rbp), %r10   # G

    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E

    # =========================================================================
    # First loop: E = A * B
    # E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    # =========================================================================

    testq %rdi, %rdi
    jle .done_loop1

    testq %rsi, %rsi
    jle .done_loop1

    testq %rdx, %rdx
    jle .done_loop1

    # We'll do the outer i loop, then j loop, then k loop.
    # For simplicity and correctness, we do scalar operations with SSE2.

    # i loop
    xorl %r8d, %r8d   # i = 0 (reuse r8d temporarily; we'll reload nm later)
    # Wait, r8 holds nm. Let me use different registers.

    # Let me reorganize: use registers carefully.
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # r12 = A, r13 = B, r14 = F, r15 = C, r11 = D, r10 = G

    # We need registers for loop counters. Let's use:
    # r10 will be overwritten, so let me save G elsewhere.

    # Actually let me redo the register allocation more carefully.

    # I'll use these for the first loop:
    # %rax = i
    # %rbx = j  
    # %rcx = k  (but rcx = nl, so save it)
    # Let me just be careful.

    # Let me save nl, nm first since we need them later.
    movq %rcx, -8(%rbp)   # save nl
    movq %r8, -16(%rbp)   # save nm

    # Loop 1: E = A * B
    # i from 0 to ni-1
    xorl %eax, %eax       # i = 0

.loop1_i:
    cmpq %rdi, %rax
    jge .done_loop1

    # For each i, j from 0 to nj-1
    xorl %ebx, %ebx       # j = 0

.loop1_j:
    cmpq %rsi, %rbx
    jge .loop1_i_next

    # E[i*nj + j] = 0.0
    movq %rsi, %rax
    imulq %rbx, %rax      # rax = i * nj (wait, rax was i, but we need i*nj+j for offset)
    # Let me compute base index for E: i * nj + j
    movq %rdi, %rax       # reload i
    # Actually, let me just compute the offset properly.

    # Let me restart the inner computation more carefully.
    # For given i (in some register) and j (in some register):
    # E_ptr = E + i * nj + j
    # For k in 0..nk-1:
    #   A_val = A[i * nk + k]
    #   B_val = B[k * nj + j]
    #   E[i*nj+j] += A_val * B_val

    # I'll use:
    # %r10 = i (but r10 is G... let me use r10 for G temporarily, save it)
    # This is getting messy. Let me use a cleaner approach.

    # Let me just use memory and simple registers. I'll save what I need.

    # Actually, let me just write it out with explicit saves.

    # For the first triple loop, I'll use:
    # %r10 for i (save G to stack)
    # %r11 for j (but r11 = D, save D to stack)
    # %r12 for k (but r12 = A, save A to stack)
    # This is too many saves. Let me just compute offsets on the fly.

    # Simplest approach: nested loops with index computation.

    # Let me use: rax=i, rbx=j, rcx=k for the first loop
    # But rcx and rdx are arguments. Let me save them.

    # OK here's my plan: I'll save all original values to the stack and use general registers freely.

    # Actually, let me just carefully use registers. Here's what I'll do for loop 1:

    # For each i (use %r10, so save G):
    pushq %r10
    # r10 = i counter

.loop1_i2:
    cmpq %rdi, %r10
    jge .done_loop1
    # For each j (use %r11, but r11=D, so let's just use rbx)
    # Let me use rbx for j
    xorl %ebx, %ebx

.loop1_j2:
    cmpq %rsi, %rbx
    jge .loop1_i_next2

    # Compute E offset: i * nj + j
    movq %r10, %rax
    imulq %rsi, %rax      # rax = i * nj
    addq %rbx, %rax       # rax = i * nj + j
    # r9 + rax = &E[i*nj+j]
    movsd ($zero, %rax), %xmm0   # Wait, that's not right. Let me store 0.0.
    # Store 0.0 to E[i*nj+j]
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r9,%rax)

    # Now sum over k
    xorl %ecx, %ecx       # k = 0
    # But wait, we need a separate accumulator in xmm0

    # Load E[i*nj+j] into xmm0 (it's 0.0, but let's be explicit)
    # Actually it's already 0.0, so we can start accumulating.

.loop1_k:
    cmpq %rdx, %rcx
    jge .loop1_k_done

    # A[i*nk + k]
    movq %r10, %rax
    imulq %rdx, %rax      # i * nk
    addq %rcx, %rax       # i * nk + k
    movsd (%r12,%rax), %xmm1   # A[i*nk+k]

    # B[k*nj + j]
    movq %rcx, %rax
    imulq %rsi, %rax      # k * nj
    addq %rbx, %rax       # k * nj + j
    movsd (%r13,%rax), %xmm2   # B[k*nj+j]

    mulsd %xmm2, %xmm1    # xmm1 = A_val * B_val
    addsd %xmm1, %xmm0    # xmm0 += product

    incq %rcx
    jmp .loop1_k

.loop1_k_done:
    movsd %xmm0, (%r9,%rax)  # Wait, rax has been overwritten! 
    # I need to save the E offset. Let me fix this.

    # Let me redo this more carefully.

    # OK I'm going to rewrite this more carefully.
    # Let me abort this approach and write it cleanly.

    # For now, let me just mark that I need to rewrite.

    incq %rbx
    jmp .loop1_j2

.loop1_i_next2:
    incq %r10
    jmp .loop1_i2

.done_loop1:
    popq %r10

    # This is getting too complicated with the register juggling.
    # Let me restart with a cleaner approach.

    # Actually, I realize I should just write it more carefully from the start.
    # Let me rewrite the entire function.

    jmp .cleanup   # This won't work, let me just write it properly.

.cleanup:
    # This is a mess. Let me write it from scratch in the actual output.

    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size mm3, .-mm3
