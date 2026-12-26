.globl prefix_sum
.text
.align 16

prefix_sum:
    # Parameters (System V ABI):
    # rdi = n (number of elements)
    # rsi = a (pointer to source data)
    # rdx = out (pointer to destination data)
    
    # Move 'n' to rcx for loop counting
    movq %rdi, %rcx
    
    # Initialize running sum (sum = 0)
    # Use AVX2 to zero out the running sum vector register
    vpxor %ymm1, %ymm1, %ymm1 
    
    # Check if n is large enough to process 4 elements at a time (AVX2 path)
    cmpq $4, %rcx
    jl .Lremainder

.Lloop_avx:
    # Load 4 long (64-bit) elements from 'a'
    # vmovdqu handles unaligned memory addresses
    vmovdqu (%rsi), %ymm0
    
    # Add to running sum
    vpaddq %ymm0, %ymm1, %ymm1
    
    # Perform Inclusive Prefix Sum within the vector
    # We need to shift the previous vector's last element to the front
    # of the current vector so the addition propagates across blocks.
    
    # 1. Shift the running sum 1 element to the right (64 bits / 8 bytes).
    #    [s0, s1, s2, s3] -> [0, s0, s1, s2]
    #    We use the shuffle instruction for 64-bit granularity.
    vpermq $0x93, %ymm1, %ymm2 
    
    # 2. Extract the last element of the PREVIOUS vector into the front of the current vector.
    #    The "previous block sum" is s3 (before adding current block).
    #    However, ymm1 is now {sum0, sum1, sum2, sum3} where sum_x includes all a[0..current].
    #    We need to add sum(current-1) to every element of the current block.
    
    # Alternative, cleaner mathematical approach for Inclusive Prefix Sum across vectors:
    # Let S_prev be the sum of the previous 4 elements.
    # Let V be the current 4 elements.
    # result = S_prev + Prefix(V)
    
    # Since we added V to ymm1, ymm1 now contains correct block-internal sums.
    # We just need to add sum(prev elements) to the whole vector.
    
    # Recover sum(prev elements): It is the highest qword of ymm1 before we added V.
    # But we already added V. So ymm1[3] = sum(prev) + V[3].
    
    # Let's reset and do it cleanly inside the loop:
    # 1. Load V
    # 2. Compute Prefix(V) in ymm2
    # 3. Load S_prev (scalar, kept in xmm/ymm high element or GPR)
    # 4. Add S_prev to all of ymm2
    
    # Let's optimize the cross-block propagation logic using "shuffle after add" trick.
    
    # Current state: ymm1 = [S0, S1, S2, S3] (correct partial sums within block + global offset)
    # To prepare for next block, we need the cumulative sum of S3 to be available.
    
    # Algorithm for AVX Inclusive Prefix Sum Loop:
    # ymm1 holds the "Global Offset Vector": [X, X, S_prev, S_prev + S_CurrentBlock]
    # Actually, we just need ymm1 to hold [S_prev, S_prev, S_prev, S_prev] for the NEXT iteration.
    
    # Let's execute standard sequence:
    
    # ymm1 currently holds the correct output for this iteration.
    # Save output
    vmovdqu %ymm1, (%rdx)
    
    # Prepare ymm1 for next iteration.
    # We need ymm1 to contain [S_total, S_total, S_total, S_total]
    # where S_total is the cumulative sum up to this point.
    # Currently ymm1 is [d0, d1, d2, d3] where d3 is S_total.
    
    # We can achieve this by recursively shifting and adding if we just want the sum,
    # but simpler: just broadcast the high element.
    # vextracti128 can get the high lane, then shuffle.
    vextracti128 $1, %ymm1, %xmm2      # Get high lane [d2, d3]
    vpunpckhqdq %xmm2, %xmm2, %xmm2    # [d3, d3]
    vinserti128 $1, %xmm2, %ymm2, %ymm1 # ymm1 = [d3, d3, d3, d3]
    
    # Advance pointers and decrement counter
    addq $32, %rsi
    addq $32, %rdx
    subq $4, %rcx
    
    cmpq $4, %rcx
    jge .Lloop_avx

.Lremainder:
    # Check if we have any elements left
    testq %rcx, %rcx
    jle .Ldone

.Lloop_scalar:
    # Load next element
    movq (%rsi), %rax
    
    # Get current global sum (it's in the low qword of ymm1/XMM1)
    # We can access the low 64 bits of the vector register as %rax? No, %rdi? No.
    # Use %rdi / %r8 or just vector add scalar.
    # Let's use a GPR for the tail sum accumulation to keep it simple.
    # Wait, the sum is currently in the vector. Let's extract it first if in remainder path.
    # Actually, since remainder path < 4, we can just extract sum once.
    
    # Optimization: Just use a GPR for scalar loop.
    # Extract total sum from vector to rax (or 8rd).
    vmovq %xmm1, %r8       # r8 = current total sum
    
.Lscalar_loop:
    addq (%rsi), %r8       # r8 += *a
    movq %r8, (%rdx)       # *out = r8
    addq $8, %rsi
    addq $8, %rdx
    decq %rcx
    jnz .Lscalar_loop

.Ldone:
    ret
