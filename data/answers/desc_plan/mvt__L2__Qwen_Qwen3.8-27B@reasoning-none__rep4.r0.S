    .text
    .globl mvt
    .type mvt, @function

mvt:
    # Arguments:
    # %rdi = n
    # %rsi = x1 (pointer to double)
    # %rdx = x2 (pointer to double)
    # %rcx = y_1 (pointer to double)
    # %r8  = y_2 (pointer to double)
    # %r9  = A (pointer to double, row-major n x n)
    
    # We will use AVX2 for the computation.
    # No callee-saved registers are strictly needed if we manage pointers carefully, 
    # but we might use %rbx and %r12-%r15 for temporaries. Let's be safe and push/pop if needed.
    # Actually, we can stick to caller-saved registers for speed if we structure loops well.
    # However, we need to preserve arguments across the two main parts.
    # Let's save all pointer args to local variables using callee-saved regs or stack.
    # To be safe and simple, I will push %rbx, %r12, %r13, %r14, %r15.
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Load args into callee-saved or dedicated working registers
    movq  %rdi, %r15    # r15 = n
    movq  %rsi, %r14    # r14 = x1
    movq  %rdx, %r13    # r13 = x2
    movq  %rcx, %r12    # r12 = y1
    movq  %r8,  %rbx    # rbx = y2
    movq  %r9,  %rax    # rax = A (temp, we'll keep A in a register too, maybe r11?)
    # Let's use %r11 for A pointer base
    movq  %r9,  %r11    # r11 = A
    
    # Pre-compute some constants
    # n8 = n * 8
    movq  %r15, %r10
    imulq $8, %r10      # r10 = n * 8 (byte stride for rows)
    
    # --- Part 1: x1 += A * y1 ---
    # x1[i] += sum_{j=0}^{n-1} A[i*n+j] * y1[j]
    
    movq  $0, %r12      # We'll reuse r12 for loop counter i? No, r12 holds y1.
    # Let's use %rcx as loop counter i (it's caller saved and currently holds y1, but we have y1 in r12)
    # Actually, let's just use %rcx for i.
    
    xorq  %rcx, %rcx    # i = 0
    
    # Check if n == 0 (problem says n>=1, but good practice)
    # We assume n >= 1.
    
    l1_outer:
    cmpq  %r15, %rcx
    jge   l1_done       # if i >= n, done
    
    # i is in %rcx
    # A_row_ptr = A + i * n * 8 = r11 + rcx * r10
    movq  %rcx, %r8
    imulq %r10, %r8     # r8 = i * n * 8
    leaq  (%r11, %r8), %r9   # r9 = A + i*n*8 (start of row i)
    
    # y1_ptr = r12 (constant y1 base)
    # acc = 0
    vzeroupper
    vpxor %ymm0, %ymm0   # acc = 0
    vpxor %ymm1, %ymm1   # temp
    
    # Inner loop j from 0 to n-1
    xorq  %rdx, %rdx    # j = 0
    # We can unroll by 4 (AVX width)
    # n is in r15
    
    # Calculate number of full AVX iterations: n / 4
    movq  %r15, %rax
    shrq  $2, %rax      # rax = n / 4
    movq  %rax, %r10    # r10 = num_iter
    
l1_inner:
    cmpq  $0, %r10
    jle   l1_tail
    
    # Load y1_vec from y1 + j*8 (j is offset in elements, so byte offset is j*8)
    # Wait, j in my loop counter above was 0, but I'm using r10 as count down.
    # Let's restart inner loop logic.
    
    # Let's use a standard count-up loop for clarity in implementation, or count-down.
    # Count-down is often faster.
    
    # Let's rewrite Part 1 inner loop properly.
    # We are at row i (r9 points to start of row).
    # We need to dot product A_row and y1.
    
    # Let's use %rdi as j counter? No, rdi is caller saved, fine.
    # But we need n for bounds.
    
    # Let's stick to the plan:
    # num_iter = n >> 2
    # remainder = n & 3
    
    # We already have num_iter in r10 (from previous thought, but let's redo cleanly).
    
    # Reset inner loop setup
    movq  %r15, %rax
    shrq  $2, %rax      # rax = n / 4
    movq  %rax, %rdi    # rdi = num_vec_iters
    andq  $3, %r15      # Wait, we need n later. Let's not destroy r15.
    # Let's use %rax for n/4 and %rax for remainder calc?
    # movq %r15, %rax; shrq $2, %rax -> rax = n/4
    # andq $3, %r15 destroys n. Bad.
    
    # Let's use temporary registers carefully.
    # r15 = n
    # r11 = A base
    # r12 = y1 base
    # r14 = x1 base
    # r13 = x2 base
    # rbx  = y2 base
    # r10 = n*8
    
    # Inside l1_outer:
    # r9 = current row pointer
    # rcx = i
    
    # Vector accumulator in ymm0
    vpxor %ymm0, %ymm0
    
    # j = 0
    xorq  %rax, %rax    # rax = j (element index)
    
    # Full AVX loop
    movq  %r15, %rdi    # rdi = n
    shrq  $2, %rdi      # rdi = n / 4 (number of AVX vectors)
    
    # We need to iterate rdi times.
    # But we also need j to track offset.
    # Let's use a count down loop.
    
    # Let's say count = n/4
    # We process 4 elements at a time.
    
    # If n < 4, rdi will be 0, skip to tail.
    
l1_vec_loop:
    cmpq  $0, %rdi
    jle   l1_vec_tail
    
    # Load A_vec from r9 + rax*8
    # Load y1_vec from r12 + rax*8
    # rax is current element offset (multiple of 4)
    
    # Address calc:
    # movq %rax, %rdx; imulq $8, %rdx -> byte offset
    # leaq (%r9, %rdx), %rdx -> A_vec addr
    # leaq (%r12, %rdx), %rcx -> y1_vec addr (careful, rcx holds i!)
    # Let's use different regs.
    
    # We have %rcx = i. We need byte offset.
    # Let's use %rdx for byte offset.
    movq  %rax, %rdx
    imulq $8, %rdx      # rdx = byte offset
    
    leaq  (%r9, %rdx), %rdx    # rdx = &A_row[j]
    leaq  (%r12, %rdx), %rcx   # rcx = &y1[j]  (overwriting i! We need i later)
    # Problem: rcx holds i. If we overwrite it, we lose i.
    # We can save i in another reg or restore.
    # Or use different regs.
    
    # Let's use %r8 for byte offset.
    # movq %rax, %r8; imulq $8, %r8
    # leaq (%r9, %r8), %r8  -> A addr
    # leaq (%r12, %r8), %r8 -> y1 addr? No, need both.
    
    # Let's use two addr regs.
    # %r8 for A addr, %rdx for y1 addr.
    
    movq  %rax, %r8
    imulq $8, %r8       # r8 = byte offset
    
    leaq  (%r9, %r8), %r8    # r8 = A_row + j*8
    leaq  (%r12, %r8), %rdx  # rdx = y1 + j*8
    
    vmovupd (%r8), %ymm1      # ymm1 = A_vec
    vmovupd (%rdx), %ymm2     # ymm2 = y1_vec
    
    vfmadd231pd %ymm1, %ymm2, %ymm0  # ymm0 += ymm1 * ymm2
    # Note: vfmadd231pd dest, src1, src2 -> dest = dest + src1*src2
    # So ymm0 = ymm0 + ymm1 * ymm2. Correct.
    
    addq  $4, %rax      # j += 4
    decq  %rdi          # count--
    jmp   l1_vec_loop
    
l1_vec_tail:
    # Handle remaining n % 4 elements
    # rax holds current element index (multiple of 4)
    # Remaining = n - rax
    movq  %r15, %rdx
    subq  %rax, %rdx    # rdx = num remaining elements
    
    # Scalar loop for tail
    # If rdx > 0
    cmpq  $0, %rdx
    jle   l1_end_row
    
l1_tail_loop:
    # j = rax
    movq  %rax, %r8
    imulq $8, %r8
    
    leaq  (%r9, %r8), %r8     # A_addr
    leaq  (%r12, %r8), %rdx   # y1_addr
    
    movsd (%r8), %xmm1
    movsd (%rdx), %xmm2
    
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0        # Accumulate into low lane of xmm0 (part of ymm0)
    
    incq  %rax
    decq  %rdx
    cmpq  $0, %rdx
    jg    l1_tail_loop
    
l1_end_row:
    # Reduce ymm0 to scalar sum
    # ymm0 contains 4 doubles: a, b, c, d
    # Sum = a+b+c+d
    
    # Extract upper half
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0       # xmm0 = (a+c) + (b+d) ? No.
    # ymm0 = [a, b, c, d]
    # vextractf128 $1 gets [c, d]
    # vaddpd adds element-wise: [a+c, b+d]
    
    # Now xmm0 = [a+c, b+d]
    # Move high double to low? Or use hadd?
    # Or just extract b+d and add.
    # Let's do:
    # vextractf128 $1, %ymm0, %xmm1 -> [c, d]
    # vaddpd %xmm1, %xmm0 -> [a+c, b+d]
    # Now we need (a+c) + (b+d).
    # Extract high double of xmm0? No, it's a 128-bit reg.
    # We can use vshufpd to swap, or just move.
    
    # Simpler reduction:
    # vextractf128 $1, %ymm0, %xmm1
    # vaddpd %xmm1, %xmm0
    # Now xmm0 has sum_lo = a+c, sum_hi = b+d
    # We need sum_lo + sum_hi.
    
    # Let's redo reduction cleanly.
    # ymm0 = [a, b, c, d]
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [c, d]
    vaddpd %xmm1, %xmm0             # xmm0 = [a+c, b+d]
    
    # Now add the two elements of xmm0.
    # We can use vshufpd to swap them, or extract.
    # Let's extract the second element (index 1).
    movhlps %xmm0, %xmm1            # xmm1 = [b+d, b+d] (high qword moved to low)
    vaddpd %xmm1, %xmm0             # xmm0 = [(a+c)+(b+d), ...]
    
    # Now xmm0 has the total sum in both lanes.
    
    # Add to x1[i]
    # x1_addr = r14 + i*8
    # i is in %rcx? Wait, did we preserve %rcx?
    # In l1_vec_loop, I used %rdx and %r8 for addresses. I did NOT overwrite %rcx.
    # So %rcx still holds i.
    
    movq  %rcx, %r8
    imulq $8, %r8
    leaq  (%r14, %r8), %r8          # r8 = x1 + i*8
    
    movsd (%r8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r8)
    
    # Next row
    incq  %rcx
    jmp   l1_outer

l1_done:
    # Part 1 complete
    
    # --- Part 2: x2 += A^T * y2 ---
    # x2[i] += sum_{j=0}^{n-1} A[j*n + i] * y2[j]
    
    # We will use vgatherpd for efficiency if possible, but scalar might be simpler to implement correctly without index arrays.
    # Given the complexity of gathering with dynamic indices, and that n is arbitrary, 
    # a simple scalar loop for the inner product might be acceptable unless n is large.
    # However, the prompt allows AVX2. Let's try a vectorized approach with gather.
    
    # To use vgatherpd, we need an index array in memory or generate indices in registers.
    # vgatherpd ymm, index_reg, mem[base + index]
    # The index must be an array of 4 64-bit integers.
    # We can store indices in a local stack variable.
    
    # Let's allocate 32 bytes on stack for indices.
    subq  $32, %rsp
    
    # We need to generate indices for A[j*n + i] for j = 0, 1, 2, 3.
    # Byte offset = j * n * 8 + i * 8.
    # Let base_off = i * 8.
    # Let stride = n * 8.
    # indices[0] = base_off + 0 * stride
    # indices[1] = base_off + 1 * stride
    # indices[2] = base_off + 2 * stride
    # indices[3] = base_off + 3 * stride
    
    # We can precompute a vector [0, stride, 2*stride, 3*stride] and add base_off?
    # Or just store 4 scalars.
    
    # Let's use a simpler approach: if n is small, scalar. If n is large, gather.
    # Actually, generating the indices on the fly per j-block is cheap.
    
    # Outer loop i from 0 to n-1
    xorq  %rcx, %rcx    # i = 0
    
l2_outer:
    cmpq  %r15, %rcx
    jge   l2_done
    
    # i = rcx
    # base_off = i * 8
    movq  %rcx, %r8
    imulq $8, %r8       # r8 = i * 8
    
    # stride = n * 8 (in r10)
    
    # Generate indices in [rsp, rsp+32)
    # idx[0] = r8 + 0
    # idx[1] = r8 + r10
    # idx[2] = r8 + 2*r10
    # idx[3] = r8 + 3*r10
    
    movq  %r8, (%rsp)
    addq  %r10, %r8
    movq  %r8, 8(%rsp)
    addq  %r10, %r8
    movq  %r8, 16(%rsp)
    addq  %r10, %r8
    movq  %r8, 24(%rsp)
    
    # Accumulator
    vpxor %ymm0, %ymm0
    
    # Inner loop j from 0 to n-1
    # We process 4 j's at a time.
    # j is element index for y2 and row index for A.
    
    movq  %r15, %rdi    # rdi = n
    shrq  $2, %rdi      # rdi = n / 4
    xorq  %rax, %rax    # rax = j (element offset)
    
l2_vec_loop:
    cmpq  $0, %rdi
    jle   l2_vec_tail
    
    # Load y2_vec from rbx + rax*8
    movq  %rax, %r8
    imulq $8, %r8
    leaq  (%rbx, %r8), %r8    # r8 = y2 + j*8
    
    # Gather A column elements
    # Base is A (r11). Indices are in (%rsp).
    # But wait, the indices we stored are for j=0,1,2,3.
    # For the next block (j=4,5,6,7), we need to update indices.
    # Currently indices are base_off + k*stride for k=0..3.
    # Next block needs base_off + (4+k)*stride.
    # So we can add 4*stride to each index, or recompute.
    # Since we're in a loop, let's just update the indices in memory.
    # Or, simpler: use a different index generation method.
    
    # Actually, vgatherpd uses the indices in the register/memory relative to the base.
    # If we just add 4*stride to the indices stored in memory, it works.
    # Let's update indices in memory after each vector iteration.
    
    vgatherpd %ymm0, (%rsp), (%r11)   # ymm0 = A[j*n+i] for j in {j..j+3}
    # Wait, vgatherpd ymm, xmm/mem indices, base.
    # The base is %r11 (A).
    # The indices are absolute byte offsets? No, they are added to base.
    # Our indices in (%rsp) are byte offsets from A.
    # So vgatherpd ymm1, (%rsp), (%r11) will load A + idx[k].
    # This is correct.
    
    # Let's use ymm1 for the gathered A values.
    vgatherpd %ymm1, (%rsp), (%r11)
    
    vmovupd (%r8), %ymm2     # ymm2 = y2[j..j+3]
    
    vfmadd231pd %ymm1, %ymm2, %ymm0  # ymm0 += ymm1 * ymm2
    
    # Update indices for next block
    # Add 4 * stride to each index
    # 4 * stride = 4 * r10
    # We can just add r10 to each 4 times, or precompute 4*stride.
    # Let's just add r10 to each of the 4 indices.
    addq  %r10, (%rsp)
    addq  %r10, 8(%rsp)
    addq  %r10, 16(%rsp)
    addq  %r10, 24(%rsp)
    
    addq  $4, %rax          # j += 4
    decq  %rdi
    jmp   l2_vec_loop
    
l2_vec_tail:
    # Handle remaining n % 4
    movq  %r15, %rdx
    subq  %rax, %rdx        # rdx = remaining
    
    cmpq  $0, %rdx
    jle   l2_end_row
    
l2_tail_loop:
    # j = rax
    # A_addr = A + j*n*8 + i*8
    # We have i*8 in? No, we have r8 from before?
    # Let's recompute i*8.
    movq  %rcx, %r8
    imulq $8, %r8           # r8 = i*8
    
    movq  %rax, %rdx
    imulq %r10, %rdx        # rdx = j * n * 8
    addq  %r8, %rdx         # rdx = j*n*8 + i*8
    leaq  (%r11, %rdx), %rdx  # rdx = A[j*n+i]
    
    # y2_addr = rbx + rax*8
    movq  %rax, %r8
    imulq $8, %r8
    leaq  (%rbx, %r8), %r8    # r8 = y2[j]
    
    movsd (%rdx), %xmm1       # A_val
    movsd (%r8), %xmm2        # y2_val
    
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    
    incq  %rax
    decq  %rdx
    cmpq  $0, %rdx
    jg    l2_tail_loop
    
l2_end_row:
    # Reduce ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0
    movhlps %xmm0, %xmm1
    vaddpd %xmm1, %xmm0
    
    # Add to x2[i]
    movq  %rcx, %r8
    imulq $8, %r8
    leaq  (%r13, %r8), %r8    # r8 = x2 + i*8
    
    movsd (%r8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r8)
    
    incq  %rcx
    jmp   l2_outer
    
l2_done:
    addq  $32, %rsp
    vzeroupper
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    ret

    .size mvt, .-mvt
