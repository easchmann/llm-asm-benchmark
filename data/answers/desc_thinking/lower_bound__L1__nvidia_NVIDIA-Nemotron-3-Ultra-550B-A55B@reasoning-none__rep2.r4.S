.section .text
.global lower_bound
.type lower_bound, @function
.align 16

lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    # Save non-volatile registers we use
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # r12 = n, r13 = sorted, r14 = q, r15 = keys
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15

    testq   %r14, %r14
    jle     .Ldone_queries  # q <= 0 (should not happen per spec)

    # Check if we have at least 4 queries for vectorization
    cmpq    $4, %r14
    jl      .Lscalar_loop

.Lvector_loop:
    # Process 4 queries at a time with AVX2
    # r14 = queries remaining, r15 = keys, r13 = sorted, r12 = n, r8 = idx
    # Load 4 keys (256-bit = 4 x 64-bit)
    vmovdqu (%r15), %ymm0
    
    # low = 0, high = n for each key
    vxorpd  %ymm1, %ymm1, %ymm1        # ymm1 = low = 0
    vpbroadcastq %r12, %ymm2           # ymm2 = high = n
    
    # Constant 1 for mid+1
    movq    $1, %rax
    vmovq   %rax, %xmm3
    vpbroadcastq %xmm3, %ymm3          # ymm3 = 1
    
    # All-ones mask
    vpcmpeqq %ymm7, %ymm7, %ymm7       # ymm7 = all ones

    # Binary search loop
.Lbin_search_loop:
    # mid = (low + high) >> 1
    vpaddq  %ymm1, %ymm2, %ymm4
    vpsrlq  $1, %ymm4, %ymm4           # mid in ymm4
    
    # Check if any low < high (i.e., high > low)
    vpcmpgtq %ymm1, %ymm2, %ymm5       # ymm5 = (high > low)
    vptest  %ymm5, %ymm5
    jz      .Lbin_search_done

    # We need to gather sorted[mid] for active lanes only
    # vpgatherqq requires indices with high bit set for active lanes
    # Convert comparison mask to gather mask (high bit of each qword)
    vpsrad  $31, %ymm5, %ymm6          # ymm6 = 0xFFFFFFFF or 0 per dword
    vpsllq  $32, %ymm6, %ymm6          # ymm6 = 0xFFFFFFFF00000000 or 0 per qword
    vpor    %ymm4, %ymm6, %ymm6        # ymm6 = mid | gather_mask (high bit set for active)
    
    # Gather sorted[mid] for active lanes
    # VSIB addressing: base + index_vector * scale
    vpgatherqq (%r13,%ymm6,8), %ymm6   # ymm6 = sorted[mid] for active, garbage for inactive

    # Compare with keys (ymm0): we want sorted[mid] >= key
    # mask = (key > sorted[mid])
    vpcmpgtq %ymm6, %ymm0, %ymm5       # ymm5 = (key > sorted[mid])
    
    # Update high and low:
    # For lanes where (key > sorted[mid]): low = mid + 1
    # For lanes where (key <= sorted[mid]): high = mid
    # high = blend(high, mid, ~mask)
    vpxor   %ymm5, %ymm7, %ymm6        # ymm6 = ~mask
    vpblendvb %ymm6, %ymm4, %ymm2, %ymm2   # ymm2 = high = (~mask) ? mid : high
    
    # low = blend(low, mid+1, mask)
    vpaddq  %ymm3, %ymm4, %ymm6        # ymm6 = mid+1
    vpblendvb %ymm5, %ymm6, %ymm1, %ymm1   # ymm1 = low = mask ? mid+1 : low

    jmp     .Lbin_search_loop

.Lbin_search_done:
    # After loop, low == high == answer for each key.
    # Store ymm1 (low) to idx
    vmovdqu %ymm1, (%r8)
    
    # Advance pointers
    addq    $32, %r15    # 4 keys * 8 bytes
    addq    $32, %r8     # 4 idx * 8 bytes
    subq    $4, %r14
    cmpq    $4, %r14
    jge     .Lvector_loop

    # Handle remaining queries (0-3) with scalar
.Lscalar_loop:
    testq   %r14, %r14
    jle     .Ldone_queries

.Lscalar_one:
    # Process one query
    movq    (%r15), %rax       # key
    xorq    %rdx, %rdx         # low = 0
    movq    %r12, %rcx         # high = n
    # binary search
.Lbin_loop:
    cmpq    %rdx, %rcx
    jle     .Lbin_done
    leaq    (%rdx,%rcx), %rsi
    shrq    $1, %rsi           # mid
    movq    (%r13,%rsi,8), %rdi # sorted[mid]
    cmpq    %rax, %rdi
    jge     .Lhigh_mid
    leaq    1(%rsi), %rdx      # low = mid+1
    jmp     .Lbin_loop
.Lhigh_mid:
    movq    %rsi, %rcx         # high = mid
    jmp     .Lbin_loop
.Lbin_done:
    movq    %rdx, (%r8)        # store answer
    addq    $8, %r15
    addq    $8, %r8
    decq    %r14
    jne     .Lscalar_one

.Ldone_queries:
    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size lower_bound, .-lower_bound
