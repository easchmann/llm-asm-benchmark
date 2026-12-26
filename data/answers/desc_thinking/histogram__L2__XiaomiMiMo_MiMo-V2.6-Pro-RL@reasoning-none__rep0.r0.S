.globl histogram
.text
histogram:
    # Arguments:
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist
    
    pushq %rbx

    # Zero out histogram buffer
    # rax = hist pointer for zeroing
    movq %rcx, %rax
    xorq %r10, %r10
    vpxor %ymm9, %ymm9, %ymm9

init_loop:
    vmovdqu %ymm9, (%rax)
    addq $32, %rax
    addq $4, %r10
    cmpq %rdx, %r10
    jl init_loop

    # Check if main loop is needed
    cmpq $4, %rdi
    jl scalar_loop_start

    # Main AVX2 loop
    # rcx = hist
    # rsi = data
    # rbx = i (offset in elements, will be incremented by 4 each iteration)
    xorq %rbx, %rbx
    subq $3, %rdi          # Adjust loop counter (we stop if i >= n-3)

main_loop:
    # Load 4 elements of data
    vmovdqu (%rsi, %rbx, 8), %ymm8
    
    # Update Hist[b0] (virtual)
    vextracti128 $0, %ymm8, %xmm0
    vpextrq $0, %xmm0, %r10
    vpaddq (%rcx, %r10, 8), %xmm7, %xmm7 # Wait, this syntax for vector scalar is tricky.
    # Correct approach: pextrq index, vextract, add scalar.
    
    # Let's rewrite the inner loop logic using explicit extract and AVX2 adds.
    # We need to handle the collisions.
    
    # Load the four indices
    vmovdqu (%rsi, %rbx, 8), %ymm8
    # Indices are in xmm0 (x0, x1), xmm1 (x2, x3) roughly

    # Let's use GPRs for indices to check for collisions
    vextracti128 $0, %ymm8, %xmm0
    vpextrq $0, %xmm0, %r10  # idx0 (load_idx)
    vpextrq $1, %xmm0, %r8   # idx1 (cnt_idx)
    
    # Check pair (0, 1)
    cmpq %r8, %r10
    jne do_pair_01
    
    # Collision (0 == 1)
    vextracti128 $1, %ymm8, %xmm1
    vpextrq $0, %xmm1, %r9 # idx2
    
    cmpq %r9, %r8
    jne do_collision_001
    
    # Overlap (0 == 1 == 2)
    vpextrq $1, %xmm1, %rax # idx3
    
    cmpq %rax, %r9
    jne do_collision_0012
    
    # Overlap (0 == 1 == 2 == 3)
    vpaddq (%rcx, %r10, 8), %ymm10, %ymm11 # placeholder 
    # Correct scalar increment for 4
    movq (%rcx, %r10, 8), %r11
    addq $4, %r11
    movq %r11, (%rcx, %r10, 8)
    jmp next_iter

do_collision_0012: # 0==1==2 != 3
    # 0,1,2 same
    movq (%rcx, %r10, 8), %r11
    addq $3, %r11
    movq %r11, (%rcx, %r10, 8)
    
    # 3
    movq (%rcx, %rax, 8), %r11
    addq $1, %r11
    movq %r11, (%rcx, %rax, 8)
    jmp next_iter

do_collision_001: # 0==1 != 2
    # 0,1 same
    movq (%rcx, %r10, 8), %r11
    addq $2, %r11
    movq %r11, (%rcx, %r10, 8)
    
    # 2 (r10 is used, r8 is free)
    # Wait, r9 is idx2.
    # Check 2 and 3
    vpextrq $1, %xmm1, %rax # idx3
    cmpq %rax, %r9
    jne do_collision_001_pairs5
    
    # 2==3
    movq (%rcx, %r9, 8), %r11
    addq $2, %r11
    movq %r11, (%rcx, %r9, 8)
    jmp next_iter

do_collision_001_pairs5:
    # 2 != 3
    addq $1, (%rcx, %r9, 8)
    addq $1, (%rcx, %rax, 8)
    jmp next_iter

do_pair_01: # 0 != 1
    # Could still have 0!=1, 2!=3, but 0==2 or 0==3 etc.
    # To be safe and fast, we handle 0!=1. Then handle 2, 3 recursively.
    
    # Update 0
    addq $1, (%rcx, %r10, 8)
    # Update 1
    addq $1, (%rcx, %r8, 8)
    
    # Now 2 and 3
    vextracti128 $1, %ymm8, %xmm1
    vpextrq $0, %xmm1, %r9 # idx2
    vpextrq $1, %xmm1, %rax # idx3
    
    cmpq %rax, %r9
    jne do_separate_23
    # 2 == 3
    addq $2, (%rcx, %r9, 8)
    jmp next_iter
    
do_separate_23:
    addq $1, (%rcx, %r9, 8)
    addq $1, (%rcx, %rax, 8)
    jmp next_iter

next_iter:
    addq $4, %rbx
    cmpq %rdi, %rbx
    jl main_loop
    
    # Loop Done. Prepare for scalar.
    addq $3, %rdi # Restore n
    # Update data ptr for scalar
    leaq (%rsi, %rbx, 8), %rsi
    movq %rdi, %r10
    subq %rbx, %r10
    movq %r10, %rdi

scalar_loop_start:
    testq %rdi, %rdi
    jz finish

scalar_loop:
    movq (%rsi), %rax
    addq $1, (%rcx, %rax, 8)
    addq $8, %rsi
    decq %rdi
    jnz scalar_loop

finish:
    popq %rbx
    vzeroupper
    ret
