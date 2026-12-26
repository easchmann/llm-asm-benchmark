    .text
    .globl bicg
    .type bicg, @function

bicg:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # %rdi: m
    # %rsi: n
    # %rdx: A
    # %rcx: s
    # %r8:  q
    # %r9:  p
    # 8(%rsp) + 40 (prologue pushes) : r

    movq    40(%rsp), %r15     # r pointer
    movq    %rdi, %r12         # m
    movq    %rsi, %r13         # n

    # Zero out s[0..m-1]
    # s is in %rcx
    # m is in %r12
    movq    %rcx, %rbx         # ptr to s
    xorq    %r14, %r14         # count / i
    # Use AVX to zero quickly? Or just scalar loop.
    # Let's use a loop.
    # Zero loop
    testq   %r12, %r12
    je      bicg_main_loop     # if m==0 (not possible per spec, but safe)

zero_loop:
    vmovapd %ymm0, %ymm0       # zero
    # We can zero 4 doubles at a time if m >= 4
    # But simple scalar is fine for correctness, or use a small vector loop.
    # Let's stick to simple scalar to avoid alignment issues or complexity, 
    # or use AVX with mask if m is large? 
    # Actually, just a simple loop:
    # We will just use a vector loop for zeroing to be efficient.
    # But since we need to support arbitrary m, and alignment is not guaranteed,
    # and we are using AVX, let's just do a scalar loop for zeroing to be safe and simple.
    # Or better:
    # movsd %xmm0, (%rbx)
    # addq $8, %rbx
    # decq %r12
    # jnz zero_loop
    # This clobbers %r12 (m). We need m later.
    # So we need a temporary counter.
    movq    %r12, %r14         # count = m
    xorpd   %xmm0, %xmm0
zero_s_loop:
    movsd   %xmm0, (%rbx)
    addq    $8, %rbx
    decq    %r14
    jnz     zero_s_loop

bicg_main_loop:
    # Outer loop: i = 0 to n-1
    # %r13 = n
    # %r14 = i (initialized to 0 from previous zeroing if m>0, but if m==0 it was 0. 
    # If m>0, r14 is now 0. If m==0, r14 is 0. So r14=0 is correct for i start.)
    # Wait, if m>0, the zero loop ended with r14=0.
    # If m==0, we jumped here with r14=0 (initialized before test).
    # So %r14 is ready as i.

    testq   %r13, %r13
    je      bicg_done

    movq    $0, %r14           # i = 0

outer_loop:
    # Current row index i is in %r14
    # Compute pointer to A_row: A + i*m
    # A is in %rdx
    # m is in %r12
    # i*m
    movq    %r14, %r11         # temp i
    imulq   %r12, %r11         # r11 = i * m
    leaq    (%rdx,%r11,8), %r11 # r11 = A + i*m*8 (pointer to start of row)

    # Load r[i]
    # r is in %r15
    # r[i] is at r + i*8
    movsd   (%r15,%r14,8), %xmm0 # xmm0 = r[i]
    # Broadcast r[i] to a vector?
    # For the s update: s[j] += A_row[j] * r[i]
    # We can broadcast r[i] to YMM.
    # But we also need to compute q[i] = dot(A_row, p).
    
    # Initialize accumulators for q[i]
    # We will use vector accumulation for the dot product.
    # Let's use 4 YMM registers for partial sums to reduce dependency chains?
    # Or just one YMM register and accumulate?
    # With AVX, we can do:
    # acc = 0
    # loop j:
    #   load A_vec, p_vec
    #   acc += A_vec * p_vec
    #   s_vec += A_vec * r[i]
    # This is a serial dependency on acc.
    # To improve, use 4 accumulators: acc0, acc1, acc2, acc3.
    # But let's keep it simple first. If performance is not the only concern, 
    # correctness is key. The prompt asks for implementation, usually implying reasonable performance.
    # Let's use 4 accumulators for the dot product to break dependencies.
    
    vzeroupper
    vmovapd %ymm0, %ymm0       # zero
    vmovapd %ymm0, %ymm1       # acc0
    vmovapd %ymm0, %ymm2       # acc1
    vmovapd %ymm0, %ymm3       # acc2
    vmovapd %ymm0, %ymm4       # acc3
    
    # Broadcast r[i] to YMM for s update
    vbroadcastsd %xmm0, %ymm5  # ymm5 = r[i]

    # Inner loop over j
    # m is in %r12
    # We will process 4 doubles at a time.
    # j from 0 to m-1
    
    # Calculate number of full AVX iterations: m / 4
    movq    %r12, %r10         # temp m
    movq    %r10, %r16?        # r16 is caller saved, can use. 
    # Actually, let's just use a loop counter.
    # Let's use %r10 as the counter for the inner loop (in steps of 4? or bytes?)
    # Let's use number of elements processed.
    # max_vec_iter = m / 4
    
    # Setup pointers
    movq    %r11, %r16         # ptr A_row (using r16 as temp pointer? r16 is caller saved)
    movq    %rcx, %r17         # ptr s (r17 caller saved)
    movq    %r9,  %r18         # ptr p (r18 caller saved)
    # Wait, max general purpose registers.
    # We are using:
    # rdi, rsi, rdx, rcx, r8, r9 (args)
    # rbx, r12, r13, r14, r15 (callee saved, in use)
    # rbp, rsp
    # r10, r11, r16, r17, r18 are free (caller saved).
    
    # Let's define:
    # r11: A_row base (calculated above, but we moved it to r16? No, r11 holds the offset or ptr?)
    # Above: leaq (%rdx,%r11,8), %r11. So r11 is the pointer to A_row.
    # Let's keep r11 as A_row pointer.
    # s pointer: %rcx
    # p pointer: %r9
    
    # Counter: %r10 = 0
    # Limit: %r12 = m
    
    # We need to handle the tail (m % 4).
    # Let's compute main loop count: m / 4
    movq    %r12, %r10
    sarq    $2, %r10           # r10 = m / 4
    
    # Inner main loop
    # We will loop r10 times.
    # But we also need to handle the tail.
    # Let's do the main loop for multiples of 4.
    
    # If r10 > 0
    testq   %r10, %r10
    je      inner_tail_start   # if m < 4, skip main loop? No, m>=1. If m<4, r10=0.
    
    # We need to iterate r10 times.
    # But r10 is the count. We can use it as a counter.
    # However, we need the offset.
    # Let's use %rbx as the offset in bytes? Or element index?
    # Let's use %rbx as element index j.
    # j starts at 0, increments by 4.
    # Limit for main loop: (m/4)*4
    
    movq    $0, %rbx           # j = 0
    
    # Calculate limit index for main loop
    # limit_j = r10 * 4
    # We can just loop r10 times and increment rbx by 4.
    
inner_main_loop:
    # Load A_row[j..j+3]
    # Address: r11 + rbx*8
    vmovupd (%r11,%rbx,8), %ymm6   # ymm6 = A_vec
    
    # Load p[j..j+3]
    vmovupd (%r9,%rbx,8), %ymm7    # ymm7 = p_vec
    
    # Calculate products for q: A_vec * p_vec
    vmulpd  %ymm6, %ymm7, %ymm8    # ymm8 = A_vec * p_vec
    
    # Accumulate to acc0
    vaddpd  %ymm8, %ymm1, %ymm1    # acc0 += prod
    
    # Calculate contribution to s: A_vec * r[i]
    # ymm5 is r[i] broadcast
    vmulpd  %ymm6, %ymm5, %ymm9    # ymm9 = A_vec * r[i]
    
    # Load current s[j..j+3]
    vmovupd (%rcx,%rbx,8), %ymm10  # ymm10 = s_vec
    
    # Update s: s_vec += A_vec * r[i]
    vaddpd  %ymm10, %ymm9, %ymm11  # ymm11 = s_vec + prod
    # Wait, I used ymm9 for prod. 
    # s_new = s_old + (A * ri)
    # ymm9 = A * ri
    # ymm10 = s_old
    # vaddpd ymm10, ymm9, ymm11? 
    # AT&T: vaddpd src2, src1, dest => dest = src1 + src2
    # So vaddpd %ymm9, %ymm10, %ymm11 => ymm11 = ymm10 + ymm9
    vaddpd  %ymm9, %ymm10, %ymm11
    
    # Store s back
    vmovupd %ymm11, (%rcx,%rbx,8)
    
    # Increment j
    addq    $4, %rbx
    decq    %r10
    jnz     inner_main_loop
    
    # Now handle tail if m % 4 != 0
    # Tail starts at rbx (which is (m/4)*4)
    # Remaining elements: m - rbx
    
inner_tail_start:
    # Check if there are remaining elements
    # total elements = r12
    # current index = rbx
    # if rbx < r12, process tail
    
    cmpq    %rbx, %r12
    je      inner_done           # if equal, no tail
    
inner_tail_loop:
    # Process one element
    # j = rbx
    
    # Load A[j]
    movsd   (%r11,%rbx,8), %xmm8  # xmm8 = A[j]
    
    # Load p[j]
    movsd   (%r9,%rbx,8), %xmm9   # xmm9 = p[j]
    
    # q contribution: A[j] * p[j]
    mulpd   %xmm9, %xmm8          # xmm8 = A[j] * p[j]
    # Add to acc0 (low part of ymm1)
    # We need to add a scalar to a vector? 
    # Better to add to the scalar part of the accumulator.
    # Let's extract the low double from ymm1?
    # Or just use a separate scalar accumulator for the tail?
    # Since the tail is small (max 3 elements), a scalar accumulator is fine.
    # Let's initialize a scalar accumulator for the tail.
    # But we already have acc0..acc3.
    # Let's just add to the low element of ymm1.
    # This requires some shuffling or using scalar add on the memory?
    # Actually, we can do:
    # addsd xmm8, xmm1 (if xmm1 is the low part of ymm1)
    # But ymm1 is a 256-bit register. The low 128 bits are in xmm1.
    # So addsd %xmm8, %xmm1 works on the low 64 bits of xmm1.
    addsd   %xmm8, %xmm1          # acc0_low += A[j]*p[j]
    
    # s contribution: s[j] += A[j] * r[i]
    # r[i] is in %xmm0 (low 64 bits)
    # Load s[j]
    movsd   (%rcx,%rbx,8), %xmm10 # xmm10 = s[j]
    # Calculate A[j] * r[i]
    # We need A[j] again. It was in xmm8 before being multiplied by p.
    # Let's reload or keep a copy.
    # Let's reload A[j] into xmm11.
    movsd   (%r11,%rbx,8), %xmm11 # xmm11 = A[j]
    mulpd   %xmm0, %xmm11         # xmm11 = A[j] * r[i]
    addpd   %xmm11, %xmm10        # xmm10 = s[j] + A[j]*r[i]
    movsd   %xmm10, (%rcx,%rbx,8) # store s[j]
    
    # Increment j
    addq    $1, %rbx
    cmpq    %rbx, %r12
    jl      inner_tail_loop
    
inner_done:
    # Reduce accumulators ymm1, ymm2, ymm3, ymm4 to a single scalar
    # We only used ymm1 (acc0) in the main loop? 
    # In my code above, I only added to ymm1.
    # To optimize, I should have interleaved 4 independent dot products.
    # But since I didn't, ymm2, ymm3, ymm4 are still 0.
    # So the sum is just in ymm1.
    
    # Horizontal sum of ymm1
    # ymm1 contains 4 doubles: [sum0, sum1, sum2, sum3]
    # Actually, since I added the whole vector to ymm1, 
    # ymm1[0] = sum(A[0]*p[0] + A[4]*p[4] + ...)
    # ymm1[1] = sum(A[1]*p[1] + A[5]*p[5] + ...)
    # etc.
    # So I need to sum these 4 partial sums.
    
    # Reduce ymm1 to scalar
    # Method:
    # 1. Extract high 128 bits
    vextractf128 $1, %ymm1, %xmm2  # xmm2 = high half
    vaddpd    %xmm2, %xmm1, %xmm1  # xmm1 = low + high (now 2 valid doubles in low 128)
    # Now xmm1 has [sum0+sum2, sum1+sum3, ?, ?]
    # 2. Shuffle to add the two doubles
    # We need sum0+sum2 + sum1+sum3
    # Use haddpd?
    vhaddpd   %xmm1, %xmm1, %xmm1  # xmm1[0] = (sum0+sum2) + (sum1+sum3)
    
    # Store result to q[i]
    # q is in %r8
    # q[i] is at q + i*8
    movsd   %xmm1, (%r8,%r14,8)
    
    # Next row
    addq    $1, %r14
    cmpq    %r14, %r13     # n is in %r13
    jl      outer_loop
    
bicg_done:
    # Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size bicg, .-bicg
