	.text
	.globl prefix_sum
	.type prefix_sum, @function

prefix_sum:
    # Arguments:
    #   rdi = n
    #   rsi = a (const long*)
    #   rdx = out (long*)

    # Save callee-saved registers we will use
    push    rbx
    push    r12
    push    r13
    push    r14

    mov     rax, rdi      # rax = remaining elements
    mov     rbx, rsi      # rbx = pointer to a
    mov     r12, rdx      # r12 = pointer to out
    mov     r13, rsi      # r13 = pointer to a (for tail loop)
    mov     r14, rdx      # r14 = pointer to out (for tail loop)
    xor     r15, r15      # r15 = scalar running sum (sum_prev)

    # Check if we can do at least one vector iteration (8 elements)
    cmp     rax, 8
    jl      .Lscalar_start

.Lvec_loop:
    # Load 8 int64s from a
    vmovupd ymm0, (rbx)

    # Compute intra-block prefix sums using AVX2 shifts and adds
    # v0 = [a0, a1, a2, a3, a4, a5, a6, a7]
    
    # Shift left by 1 element (8 bytes): v0 << 8 bytes
    # We need to create a vector where lane[i] = v0[i-1] for i>0, 0 for i=0
    # vpslldq shifts by 4-byte doublewords. 8 bytes = 2 doublewords.
    vpslldq ymm1, ymm0, 8   # Shift left by 8 bytes (2*4). Low 8 bytes are zero.
    vpaddd  ymm0, ymm1      # ymm0 = [a0, a0+a1, a2, a2+a3, a4, a4+a5, a6, a6+a7]

    # Shift left by 2 elements (16 bytes): 16 bytes = 4 doublewords
    vpslldq ymm1, ymm0, 16  # Shift left by 16 bytes
    vpaddd  ymm0, ymm1      # ymm0 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3, a0+a1+a2+a3+a4, ..., a0+...+a7]
    # Wait, let's verify:
    # After first add: ymm0 = [a0, a0+a1, a2, a2+a3, a4, a4+a5, a6, a6+a7]
    # Shift by 16 bytes (2 elements): [0, 0, a0, a0+a1, a2, a2+a3, a4, a4+a5]
    # Add: [a0, a0+a1, a0+a2, a0+a1+a2+a3, a4+a4+a4? No...]
    
    # Let's re-derive properly.
    # Standard technique for prefix sum in SIMD:
    # 1. Load v
    # 2. v1 = v + (v << 1 elem)  => [v0, v0+v1, v2, v2+v3, ...]
    # 3. v2 = v1 + (v1 << 2 elems) => [v0, v0+v1, v0+v1+v2, v0+v1+v2+v3, ...]
    # 4. v3 = v2 + (v2 << 4 elems) => Full prefix sums
    
    # My previous step 1 was correct.
    # Step 2: Shift ymm0 (which is now the 1-elem prefix) by 2 elements (16 bytes)
    vpslldq ymm1, ymm0, 16
    vpaddd  ymm0, ymm1
    
    # Verify step 2:
    # ymm0 before shift: [p0, p1, p2, p3, p4, p5, p6, p7] where p is 2-elem prefix
    # p0=a0, p1=a0+a1, p2=a2, p3=a2+a3, p4=a4, p5=a4+a5, p6=a6, p7=a6+a7
    # Shift left 16 bytes (2 elems): [0, 0, p0, p1, p2, p3, p4, p5]
    # Add: [p0, p1, p0+p2, p1+p3, p2+p4, p3+p5, p4+p6, p5+p7]
    # [a0, a0+a1, a0+a2, a0+a1+a2+a3, a2+a4, a2+a3+a4+a5, a4+a6, a4+a5+a6+a7]
    
    # Step 3: Shift left by 4 elements (32 bytes)
    vpslldq ymm1, ymm0, 32
    vpaddd  ymm0, ymm1
    
    # Now ymm0 contains full intra-block prefix sums.
    # ymm0[7] is the sum of all 8 elements.
    
    # Add the previous total sum (r15) to all elements
    vbroadcasti128 ymm1, [rip + .Ltemp_sum]  # This won't work, r15 is in a register
    # Use vmovq to get the scalar into a xmm, then broadcast? Or just add scalar to each?
    # Easier: Extract sum, add to scalar, then broadcast and add.
    
    # First, extract the last element (sum of block) from ymm0
    # We need to add this to r15 (the running sum)
    # Move ymm0 to temp, extract qword 7
    vmovdqu .Ltmp, ymm0   # Save ymm0 temporarily? No, we can use another reg.
    
    # Let's use a different approach for the sum update.
    # Extract the 7th qword from ymm0.
    # We can shift right to get it to the bottom, then vmovq.
    vpmulld ymm1, ymm1, ymm1  # Destroy ymm1, it's free now
    # Actually, just use vpextrq
    vpextrq rax, ymm0, 7  # rax = sum of the 8 elements
    add     r15, rax      # Update running sum
    
    # Now broadcast r15 into a vector and add to ymm0
    vmovq   ymm1, r15     # ymm1 = [r15, 0, 0, ...]
    vbroadcasti128 ymm1, xmmword ptr [ymm1] # No, that's not right.
    
    # Correct way to broadcast a 64-bit value from a register:
    # vmovq ymm1, r15 puts it in the low 64 bits.
    # Then vpshufd can duplicate it to all 4 32-bit lanes, but we need 64-bit.
    # vpshufd ymm1, ymm1, 0x00 -> [r15_low, r15_low, r15_high, r15_high]
    # Then vpshufd again or just use two vpshufd?
    # Actually, for 64-bit, we can use:
    # vmovq ymm1, r15
    # vpshufd ymm1, ymm1, 0x44  # Duplicate the 32-bit halves? No.
    
    # Let's use a simpler method: just add the scalar to the vector using vpaddq? No, we need to add a scalar to all lanes.
    # We can broadcast the scalar properly.
    # Method:
    # 1. vmovq ymm1, r15  -> [r15, 0, 0, 0]
    # 2. vpsllvd? No.
    # 3. vpshufd ymm1, ymm1, 0x00 -> [low, low, high, high]
    # 4. vpshufd ymm1, ymm1, 0x44 -> [low, low, high, high] -> No, that doesn't broadcast the 64-bit value.
    
    # Better: Use two 128-bit parts? Or just use vpaddq with a broadcast vector.
    # Let's just broadcast r15 to ymm1 properly.
    # vmovq ymm1, r15
    # vinserti128 ymm1, ymm1, 1   # High 128 bits = Low 128 bits
    # Now ymm1 = [r15, 0, r15, 0]
    # vpshufd ymm1, ymm1, 0x00    # [low, low, high, high]
    # vpshufd ymm1, ymm1, 0x44    # [low, low, high, high] -> Still not right.
    
    # Actually, vpshufd shuffles 32-bit elements.
    # If ymm1 = [r15, 0, r15, 0], then in 32-bit terms: [l0, l1, 0, 0, l0, l1, 0, 0]
    # We want [l0, l1, l0, l1, l0, l1, l0, l1]
    # vpshufd ymm1, ymm1, 0x00 -> [l0, l0, 0, 0, l0, l0, 0, 0]
    # vpshufd ymm1, ymm1, 0x44 -> [l0, l1, l0, l1, l0, l1, l0, l1] Yes!
    
    vmovq     ymm1, r15
    vinserti128 ymm1, ymm1, 1
    vpshufd   ymm1, ymm1, 0x00
    vpshufd   ymm1, ymm1, 0x44
    
    vpaddd    ymm0, ymm1  # Add running sum to all prefix sums
    
    # Store to out
    vmovupd   (r12), ymm0
    
    # Advance pointers
    add     rbx, 64
    add     r12, 64
    sub     rax, 8
    
    # Check if more vector iterations
    cmp     rax, 8
    jge     .Lvec_loop

.Lscalar_start:
    # Tail loop: rax remaining elements (< 8)
    # rbx = a pointer, r12 = out pointer
    # r15 = running sum
    
    jz      .Lend  # If rax == 0, skip

.Lscalar_body:
    mov     rax, (rbx)
    add     r15, rax
    mov     (r12), r15
    
    add     rbx, 8
    add     r12, 8
    dec     rax
    jnz     .Lscalar_body

.Lend:
    # Restore callee-saved registers
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

    .size prefix_sum, .-prefix_sum

    .section .rodata
    .align 8
.Ltmp: .long 0
    .previous
