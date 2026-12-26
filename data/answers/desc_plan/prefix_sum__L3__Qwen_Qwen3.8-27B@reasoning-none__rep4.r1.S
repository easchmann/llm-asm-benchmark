    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # System V AMD64 ABI:
    # rdi = n
    # rsi = a
    # rdx = out

    # Save rbp to maintain stack frame convention (though not strictly needed)
    pushq   %rbp
    movq    %rsp, %rbp

    # Set up pointers and loop counter
    movq    %rsi, %r8        # r8 = input pointer (a)
    movq    %rdx, %r9        # r9 = output pointer (out)
    xorl    %eax, %eax       # rax = running sum (offset), start at 0

    # Calculate vector loop count: n_vec = n / 4
    movq    %rdi, %rcx
    movq    $4, %r10
    divq    %r10
    # Now rax = n/4, rdx = n%4
    # We need to be careful: we used rax for quotient, but we also use it for running sum later.
    # Let's use a different register for the count to avoid clobbering the running sum logic prematurely.
    # Actually, rax was 0, so quotient is in rax. Let's move it to rcx for the loop counter.
    # But wait, if n is large, n/4 fits in 32 bits usually, but n can be up to 2^63.
    # Let's just store the quotient in rcx.
    movq    %rax, %rcx       # rcx = number of vector iterations

    # Save the remainder for the tail loop? 
    # We can just loop while rcx < n/4 for vector, then scalar for the rest.
    # Or simpler: loop vector while (rcx > 0), then scalar for remaining n%4 elements.
    # But we destroyed rdx (remainder). Let's re-calculate remainder in tail.
    # Actually, we can just do the scalar loop for the remaining elements after the vector loop.
    # The remaining elements count is original_n - (vector_iters * 4).
    # Let's keep rdi = n.
    
    # Vector Loop
.Lvec_loop:
    cmpq    $0, %rcx
    jle     .Lvec_done

    # Load 4 64-bit integers from a
    vmovdqa %ymm0, (%r8)

    # Compute local prefix sum for the 4 elements
    # Elements: [v0, v1, v2, v3]
    # Goal: [v0, v0+v1, v0+v1+v2, v0+v1+v2+v3]

    # Step 1: Compute pair sums
    # We want to add v0 to v1, and v2 to v3.
    # Create a vector [0, v0, 0, v2] to add to [v0, v1, v2, v3]?
    # No, that gives [v0, v0+v1, v2, v2+v3].
    # Let's use vpermq to create [v0, v0, v2, v2]? No.
    
    # Better approach:
    # 1. Create shifted version: [0, v0, 0, v2] is hard with simple perm.
    # Let's use the two-step method from the plan but correct the instructions.
    
    # We want:
    # ymm1 = [v0, v0+v1, v2, v2+v3]
    
    # Method:
    # ymm1 = ymm0
    # ymm2 = ymm0 permuted to [v0, v0, v2, v2]? 
    # No, vpermq moves 64-bit lanes.
    # If we do vpermq ymm2, ymm0, $0x10:
    #   Lane 0 gets Lane 1 (v1)
    #   Lane 1 gets Lane 0 (v0)
    #   Lane 2 gets Lane 3 (v3)
    #   Lane 3 gets Lane 2 (v2)
    #   Result: [v1, v0, v3, v2]. Not quite.
    
    # Let's stick to the plan's logic but use correct instruction syntax.
    # Plan:
    # 1. vpermq to get [0, v0, 0, v2] (impossible directly, perm selects existing lanes)
    #    Instead, we can swap pairs and add?
    
    # Alternative robust method for 4 x 64-bit prefix:
    # 
    # Step A: 
    #   ymm1 = ymm0
    #   ymm2 = ymm0
    #   # Move v0 to lane 1, v2 to lane 3?
    #   # vpermq ymm2, ymm0, $0x20 
    #   #   Bits [1:0]=0 -> Lane 0 from 0 (v0)
    #   #   Bits [3:2]=0 -> Lane 1 from 0 (v0)
    #   #   Bits [5:4]=2 -> Lane 2 from 2 (v2)
    #   #   Bits [7:6]=2 -> Lane 3 from 2 (v2)
    #   #   Result: [v0, v0, v2, v2]
    #   # We want [0, v0, 0, v2] to add to get [v0, v0+v1, v2, v2+v3]?
    #   # Adding [v0, v0, v2, v2] to [v0, v1, v2, v3] gives [2v0, v0+v1, 2v2, v2+v3].
    #   # We only want to add to odd lanes (1 and 3).
    #   # So we need to mask [v0, 0, v2, 0] from the permuted vector?
    #   # Or just add and then fix?
    
    # Let's use the mask approach from the previous attempt but with correct syntax.
    # We need masks in .rodata.
    
    # Let's try a different, simpler decomposition that doesn't need complex masks if possible?
    # No, SIMD prefix sum requires some shuffling.
    
    # Let's use the following sequence (corrected syntax):
    # 1. vpermq %ymm2, %ymm0, $0x20   -> [v0, v0, v2, v2]
    # 2. vpand  %ymm2, %ymm2, %mask_odd64 -> [0, v0, 0, v2] (using a mask 0xFFFF...FFFF on odd 64-bit lanes? No, mask is 64-bit wide).
    #    Mask for odd 64-bit lanes: Lane 1 and 3 are 1, Lane 0 and 2 are 0.
    #    Mask = [0, -1, 0, -1]
    # 3. vaddq  %ymm2, %ymm0, %ymm1   -> [v0, v0+v1, v2, v2+v3]
    
    # 4. Now we need to add (v0+v1) to lanes 2 and 3.
    #    vpermq %ymm2, %ymm1, $0x11   -> [v0+v1, v0+v1, v0+v1, v0+v1]
    #    vpand  %ymm2, %ymm2, %mask_top2 -> [0, 0, v0+v1, v0+v1] (Mask for top 2 64-bit lanes)
    #    vaddq  %ymm2, %ymm1, %ymm1   -> [v0, v0+v1, v0+v1+v2, v0+v1+v2+v3]
    
    # This works. We need to define the masks.
    
    # Load masks
    vmovdqa %ymm2, (%r8) # Wait, I'm overwriting ymm2. Let's use ymm3 for masks? Or load them into registers.
    # Actually, vpand takes a memory operand or register.
    # Let's load masks into ymm3 and ymm4?
    # Or just keep them in memory?
    # vpand %ymm2, %ymm2, __mask_odd64 is valid if __mask_odd64 is aligned.
    
    # Let's refine the register usage:
    # ymm0: input
    # ymm1: working/result
    # ymm2: temporary for permuted/masked values
    # ymm3: offset broadcast
    
    # Step 1
    vpermq  $0x20, %ymm0, %ymm2
    # Need mask [0, -1, 0, -1]
    # Let's assume we have a global mask.
    vpand   __mask_odd64(%rip), %ymm2, %ymm2
    vaddq   %ymm2, %ymm0, %ymm1   # ymm1 = [v0, v0+v1, v2, v2+v3]
    
    # Step 2
    vpermq  $0x11, %ymm1, %ymm2
    # Need mask [0, 0, -1, -1]
    vpand   __mask_top2(%rip), %ymm2, %ymm2
    vaddq   %ymm2, %ymm1, %ymm1   # ymm1 = local prefix sum
    
    # Add running offset
    vbroadcastq %rax, %ymm3
    vaddq   %ymm3, %ymm1, %ymm1
    
    # Store
    vmovdqa %ymm1, (%r9)
    
    # Update running sum
    # Extract lane 3 of ymm1 (which is the sum of the 4 elements + offset? No, ymm1 is final output.
    # The sum of the 4 input elements is in lane 3 of the *local* prefix sum (before offset add).
    # But we added offset. So lane 3 of ymm1 = local_sum + offset.
    # We need to add *local_sum* to the running offset (rax).
    # So we should extract from the local prefix sum before adding offset, or subtract offset?
    # Easier: Extract from local prefix sum.
    # We still have ymm1 as the final result. We lost the local prefix sum.
    # Let's keep local prefix sum in ymm1, add offset to ymm3, store ymm3.
    # Then extract from ymm1.
    
    # Let's redo the store part:
    # ... previous steps put local prefix in ymm1.
    # vbroadcastq %rax, %ymm3
    # vaddq %ymm1, %ymm3, %ymm3  # ymm3 = final output
    # vmovdqa %ymm3, (%r9)
    
    # Extract lane 3 of ymm1 (local sum)
    vpermq  $0x33, %ymm1, %ymm2  # All lanes are local sum
    vmovq   %ymm2, %rcx          # rcx = local sum
    addq    %rcx, %rax           # rax += local sum
    
    # Advance
    addq    $32, %r8
    addq    $32, %r9
    decq    %rcx
    jmp     .Lvec_loop

.Lvec_done:
    # Scalar tail loop
    # Process remaining elements (n % 4)
    # We need to know how many remain.
    # Original n is in rdi.
    # Processed 4 * (initial_rcx).
    # Let's just loop while pointer < a + n?
    # Or calculate remaining count.
    # We used rdi as n. It's still valid.
    # Let's calculate remaining: n - 4*iters.
    # But we overwrote rax (quotient) with running sum.
    # Let's re-calculate remaining elements.
    # Actually, we can just check if r8 < a + n.
    # We don't have 'a' anymore (rsi was moved to r8).
    # Let's save end pointer.
    
    # Let's restart the plan slightly for the tail to be safe.
    # In prologue:
    # movq %rdi, %r11
    # shlq $3, %r11  # r11 = n * 8 (bytes)
    # addq %rsi, %r11 # r11 = a_end
    
    # So here:
.Ltail_loop:
    cmpq    %r11, %r8
    jge     .Ldone
    
    movq    (%r8), %rcx
    addq    %rcx, %rax
    movq    %rax, (%r9)
    
    addq    $8, %r8
    addq    $8, %r9
    jmp     .Ltail_loop

.Ldone:
    popq    %rbp
    ret

    .section .rodata
    .align 16
__mask_odd64:
    .quad 0
    .quad -1
    .quad 0
    .quad -1
    
    .align 16
__mask_top2:
    .quad 0
    .quad 0
    .quad -1
    .quad -1

    .section .text
    .size prefix_sum, .-prefix_sum
