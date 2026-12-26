.text
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    # Arguments:
    # %rdi = long n
    # %rsi = const long *a
    # %rdx = long *out

    # Initialize accumulator for the general sum (for tail and vector broadcast)
    xorq    %rax, %rax          # rax = 0 (running sum scalar)

    # Check for empty input (n < 1)
    testq   %rdi, %rdi
    jle     .Ldone

    cmpq    $4, %rdi
    jb      .Lscalar_only_loop_start

    # --- Vectorized Setup ---
    # Move scalar sum (0) to xmm0
    movq    %rax, %xmm0         # Load 64-bit 0 to lower 64 bits of xmm0. Upper is cleared.

.Lvector_loop:
    # Load 4 longs from a
    vmovdqu (%rsi), %ymm1       # ymm1 = [a0, a1, a2, a3]
    
    # Shift elements to prepare for prefix sum
    # We need [0, a0, a1, a2] to add to [a0, a1, a2, a3] to get partial prefix
    
    # vpsrldq shifts BYTES. 8 bytes = 1 long.
    # xmm0 currently holds [sum, 0] (raw bits).
    # We want to create [sum, a0, a1, a2] inside ymm1.
    
    # Since sum is in %rsi (variable), we cannot easily use a constant shift for broadcast within ymm
    # or use a rotation easily without shuffling the broadcast sum in.
    
    # Step 1: Shift ymm1 right by 8 bytes to get [0, a0, a1, a2] in ymm1
    vpsrldq $8, %ymm1, %ymm1    # ymm1 = [0, a0, a1, a2]
    
    # Step 2: Add original values back
    # Wait, I overwrote ymm1. We need the original values.
    
    # Let's use a better approach.
    
    # 1. Load data
    vmovdqu (%rsi), %ymm1       # ymm1 = [a0, a1, a2, a3]
    
    # 2. Shift right by 8 bytes to get incoming values
    vpsrldq $8, %ymm1, %ymm2    # ymm2 = [0, a0, a1, a2]
    
    # 3. Add to get local prefix sums in ymm1
    # ymm1 = [a0, a0+a1, a1+a2, a2+a3]
    vpaddq  %ymm2, %ymm1, %ymm1 
    
    # 4. Now we have the local prefix sum. We need to propagate the carry.
    # The carry for this block is the total sum accumulated so far (in %rax / xmm0).
    
    # Problem: ymm1's first element is just a0. We need sum+a0.
    # The second is a0+a1. We need sum+a0+a1.
    
    # We can compute:
    # Block Sum = Total of ymm1 elements (last element of local prefix)
    # We calculate `Block Sum = a0+a1+a2+a3`.
    
    # However, ymm1 currently is [a0, a0+a1, a1+a2, a2+a3].
    # The last element is NOT the total sum of the block (a0+a1+a2+a3).
    # The last element is `a2+a3`. This is because the shift approach only provides 1-step dependency.
    
    # Let's use the Kogyo/Hillis-Steele style shuffle.
    
    # ymm1 = [a0, a1, a2, a3]
    
    # Step 1: Shift right 8 bytes [0, a0, a1, a2]
    vpsrldq $8, %ymm2, %ymm1    # ymm2 = [0, a0, a1, a2]
    
    # Step 2: Add [a0, a0+a1, a1+a2, a2+a3]
    vpaddq  %ymm2, %ymm1, %ymm1
    
    # Step 3: Shift right 16 bytes [0, 0, a0, a0+a1]
    vpsrldq $16, %ymm2, %ymm1   # ymm2 = [0, 0, a0, a0+a1]
    
    # Step 4: Add to ymm1
    # ymm1 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]
    vpaddq  %ymm2, %ymm1, %ymm1
    
    # Now ymm1 contains the local prefix sums.
    
    # We need to add the global sum (%rax) to all elements of ymm1.
    # We broadcast %rax to ymm0.
    vpbroadcastq %rax, %ymm0
    
    # Add global sum
    vpaddq  %ymm0, %ymm1, %ymm1
    
    # Store result
    vmovdqu %ymm1, (%rdx)
    
    # Update scalar sum (%rax)
    # The new sum is the last element of ymm1.
    vextracti128 $1, %ymm1, %xmm2    # Get upper 128 bits [ (a0..a2)+sum, (a0..a3)+sum ]
    vmovq   %xmm2, %rax              # Move quadword (Last element? No, xmm2 is [last-1, last])
    
    # We need the very last element of ymm1.
    # We can use vpermq to grab it, or extract from high lane.
    # High lane is [a0+a1+a2+sum, a0+a1+a2+a3+sum] (previous step indices shifted)
    # Actually, let's just extract the high 64 bits of the high 128 bits.
    
    vpextrq $1, %xmm2, %rax          # Extract 2nd quadword from xmm2 (which is ymm1[3])
    
    # Advance pointers and counters
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    
    # Continue if >= 4 elements remain
    cmpq    $4, %rdi
    jae     .Lvector_loop

.Lscalar_only_loop_start:
    # Check if all processed
    testq   %rdi, %rdi
    jz      .Ldone

.Lscalar_loop:
    # Load a[i]
    movq    (%rsi), %rcx
    # s = s + a[i]
    addq    %rcx, %rax
    # out[i] = s
    movq    %rax, (%rdx)
    
    # Increment pointers
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar_loop

.Ldone:
    # Clean up AVX state (optional but good practice to avoid penalties if caller uses SSE)
    vzeroupper
    ret

.size prefix_sum, .-prefix_sum
.section .note.GNU-stack,"",@progbits
