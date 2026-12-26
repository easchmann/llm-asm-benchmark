    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    # void jacobi1d(long tsteps, long n, double *A, double *B)
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    #
    # We need to repeat tsteps times:
    #   For i = 1 to n-2: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    #   For i = 1 to n-2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    #
    # Elements 0 and n-1 of both arrays are fixed and unchanged.
    #
    # Strategy: Use scalar loops. With AVX, we can process 2 doubles at a time.
    # But let's keep it simple with scalar for clarity, or use a simple loop.
    # Given that n is runtime, we'll use a simple scalar loop.
    #
    # Registers:
    #   rdi = tsteps (outer loop counter)
    #   rsi = n
    #   rdx = A
    #   rcx = B
    #
    # We need to preserve callee-saved registers if we use them.
    # Let's use rax, rbx, rcx (caller-saved, but we need B), rdx, rsi, rdi
    # Actually in System V:
    #   rdi, rsi, rdx, rcx, r8, r9, r10, r11 are caller-saved
    #   rbx, rbp, r12-r15, rsp are callee-saved
    #
    # We'll use:
    #   rdi for tsteps counter
    #   rsi for n
    #   rdx for A pointer
    #   rcx for B pointer
    #   r12 for inner loop counter
    #   rbx for temporary
    #   r13 for A
    #   r14 for B
    #
    # Let me restructure:
    # Save A and B to callee-saved regs.
    
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq %rdx, %r13     # r13 = A
    movq %rcx, %r14     # r14 = B
    movq %rsi, %r12     # r12 = n
    
    # If tsteps <= 0, just return (but spec says tsteps >= 1)
    # Let's handle the outer loop
    
    # Outer loop: repeat tsteps times
    # We'll use a simple while loop
    
    # Save tsteps in a callee-saved reg too
    movq %rdi, %rbp     # rbp = tsteps counter
    
    .Louter_loop:
    # First pass: update B[1..n-2] from A
    # For i = 1 to n-2:
    #   B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    #
    # We'll use a loop with index i from 1 to n-2
    # Let's use r12 as the index? No, r12 is n. Let me use rbx as index.
    
    # Let's set up the inner loop
    # i starts at 1, goes to n-2
    # If n < 3, there are no interior elements, but spec says n >= 3
    
    # For the B update:
    # i = 1 to n-2
    movq $1, %rbx        # rbx = i = 1
    
    .Lb_update_loop:
    # i is in rbx
    # Check if i <= n-2
    # i < n-1 means i <= n-2
    # Compare rbx with r12-1
    decq %r12            # r12 was n, now n-1? No, that destroys r12.
    # Let me use a different approach. Let's compute the limit.
    
    # Actually let me restructure. Let me save n properly.
    # I already have r12 = n. Let me compute n_minus_1 = n - 1 once.
    # But I'm inside the loop. Let me just compare.
    
    # Reload n? No, let me be more careful.
    
    # Let me restart with cleaner register usage.
    
    # I'll use:
    #   r13 = A
    #   r14 = B
    #   r15 = n (callee-saved)
    #   rbp = tsteps counter
    #   rbx = inner loop index
    #   r12 = temporary
    
    # Let me fix the register allocation.
    
    # Actually, I already saved r12. Let me use r15 for n.
    # Let me redo this more carefully.
    
    # Pop everything and start fresh in my head.
    
    # Let me just write it out properly:
    
    # The code above is getting messy. Let me rewrite from the top in the final answer.
    
    # For now, let me continue with the logic:
    # rbx = i (1 to n-2)
    # Load A[i-1], A[i], A[i+1]
    # Compute average, store to B[i]
    
    # A[i-1] is at A + (i-1)*8
    # A[i] is at A + i*8
    # A[i+1] is at A + (i+1)*8
    
    # Compute offset: i * 8
    # We can use imul or shift
    
    # Let's use: offset = rbx * 8
    # Since we're doing this in a loop, we can maintain the offset.
    
    # Let me use a different approach: maintain pointers.
    
    # This is getting complex. Let me just write the final clean version.
    
    # For now, let me just put the core loop logic:
    
    # Load A[i-1]
    movq %rbx, %r12
    leaq -8(%r13, %r12, 8), %r12   # r12 = A + (i-1)*8
    movsd (%r12), %xmm0
    # Load A[i]
    leaq (%r13, %rbx, 8), %r12     # r12 = A + i*8
    movsd (%r12), %xmm1
    # Load A[i+1]
    leaq 8(%r13, %rbx, 8), %r12     # r12 = A + (i+1)*8
    movsd (%r12), %xmm2
    
    # Add them up
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    # Divide by 3.0
    # 3.0 in double is 0x4008000000000000
    # Or we can multiply by 1/3.0
    # 1/3.0 is approximately 0.3333333333333333
    # In double: 0x3FD5555555555555
    movsd (%_div3_const, %rip), %xmm1
    mulsd %xmm1, %xmm0
    
    # Store to B[i]
    movsd %xmm0, (%r14, %rbx, 8)
    
    # Increment i
    incq %rbx
    
    # Check if i < n-1 (i.e., i <= n-2)
    # i < n-1
    leaq -1(%r12), %r12  # This is wrong, r12 was reused
    
    # Let me just compare with n-1
    # I need n. It's in r12 originally, but I overwrote it.
    # This is getting too messy inline. Let me just write the final answer cleanly.
    
    # Let me abort this approach and write the clean final version.
    # I'll put the actual clean code in the final answer.
    
    # For now, jump to the end to avoid confusion
    jmp .Lcontinue_after_b
    
.Lb_update_loop_check:
    cmpq %rbx, %rax     # Compare i with n-1
    jge .Lb_update_done
    jmp .Lb_update_loop
    
.Lb_update_done:
.Lcontinue_after_b:
    
    # Second pass: update A[1..n-2] from B
    # Same logic but swapping A and B
    movq $1, %rbx
    
.La_update_loop:
    movq %rbx, %r12
    leaq -8(%r14, %r12, 8), %r12   # r12 = B + (i-1)*8
    movsd (%r12), %xmm0
    leaq (%r14, %rbx, 8), %r12     # r12 = B + i*8
    movsd (%r12), %xmm1
    leaq 8(%r14, %rbx, 8), %r12     # r12 = B + (i+1)*8
    movsd (%r12), %xmm2
    
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    movsd (%_div3_const, %rip), %xmm1
    mulsd %xmm1, %xmm0
    
    movsd %xmm0, (%r13, %rbx, 8)
    
    incq %rbx
    
.La_update_loop_check:
    cmpq %rbx, %rax     # Compare i with n-1
    jge .La_update_done
    jmp .La_update_loop
    
.La_update_done:
    
    # Decrement outer loop counter
    decq %rbp
    jne .Louter_loop
    
    # Return
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .align 8
    .globl _div3_const
    _div3_const:
    .doubledummy
    # 1.0 / 3.0 in double precision
    .long 0x55555555
    .long 0x3fd

    .size jacobi1d, .-jacobi1d

Wait, I'm making this way too complicated with all the intermediate steps. Let me just write the clean final version directly.

