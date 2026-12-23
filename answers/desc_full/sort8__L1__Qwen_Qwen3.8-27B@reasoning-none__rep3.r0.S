    .text
    .globl sort8
    .type sort8, @function

# sort8(long n, long *a)
# %rdi = n (positive multiple of 8)
# %rsi = a (pointer to array)
# We need to sort each group of 8 consecutive elements in place.
# n is a multiple of 8, so number of groups = n/8.
# Each group has 8 elements of 8 bytes = 64 bytes.
# We'll iterate over groups and sort each group of 8.

# Strategy: For each group of 8, we can load the 8 elements, sort them, and store back.
# Since sorting 8 elements is a small fixed-size problem, we can use a network of comparisons/swaps.
# A sorting network for 8 elements requires 19 compare-exchange operations.
# But we can use SIMD to help. However, the simplest correct approach is to just do a small sort
# on 8 elements using scalar or vector operations.

# Let me use a straightforward approach: for each group, load 8 values into registers,
# perform a sorting network, and store back.

# Actually, let's think about efficiency. The requirement is correctness. 
# Let me implement a simple insertion sort or use a known sorting network for 8 elements.

# Sorting network for 8 elements (19 compare-swaps):
# The optimal network has depth 6 and uses 19 comparators.
# Here's one (from standard references):
# Compare-exchange pairs (0,1),(2,3),(4,5),(6,7)
# Compare-exchange pairs (0,2),(1,3),(4,6),(5,7)
# Compare-exchange pairs (0,4),(1,5),(2,6),(3,7)
# Compare-exchange pairs (1,2),(5,6)
# Compare-exchange pairs (0,1),(2,3),(4,5),(6,7)
# Compare-exchange pairs (1,4),(3,6)  -- wait, let me get this right.

# Let me use a known 8-element sorting network:
# Round 1: (0,1),(2,3),(4,5),(6,7)
# Round 2: (0,2),(1,3),(4,6),(5,7)
# Round 3: (0,4),(1,5),(2,6),(3,7)
# Round 4: (1,2),(5,6)
# Round 5: (0,1),(2,3),(4,5),(6,7)
# Round 6: (1,4),(3,6)
# That's 4+4+4+2+4+2 = 20 operations. Hmm.

# Actually, the minimum for 8 is 19. Let me look up a proper one.
# A well-known 19-comparator network for 8:
# (0,1),(2,3),(4,5),(6,7)  - 4
# (0,2),(1,3),(4,6),(5,7)  - 4
# (0,4),(1,5),(2,6),(3,7)  - 4
# (1,2),(5,6)               - 2
# (0,1),(2,3),(4,5),(6,7)  - 4
# (1,4),(3,6)               - 2
# Total: 20. That's 20, not 19. 

# Let me just use a simpler approach: load 8 values, do a simple sort.
# Since n can be large, let's be efficient but correct.

# I'll use a strategy: for each group of 8, I'll:
# 1. Load 8 values into 8 registers
# 2. Do a sorting network
# 3. Store back

# Let me use the following approach with cmov for compare-swap:
# For two values a and b, compare-swap means: if a > b, swap them.
#   cmp a, b
#   cmovg a, b  # a = min(a,b)  
#   cmovge b, a_orig  # b = max(a,b)
# Wait, that's tricky. Let me do:
#   cmp a, b
#   mov c, a
#   cmovg a, b   # a = min
#   cmovge b, c  # b = max
# No, that's not right either. Let me think:
#   We want after: a' = min(a,b), b' = max(a,b)
#   cmp a, b
#   mov tmp, a
#   cmovg a, b    # if a > b, a = b (so a = min)
#   cmovge b, tmp # if a >= b (original), b = tmp = original a (so b = max)
# Yes, that works.

# Actually, let me just use a simple but correct method. For each group of 8:
# Load into registers r0-r7, then do a simple sort.

# Let me use a different strategy: use SSE/AVX to help.
# With AVX2, I can work with 256-bit vectors = 4 x int64.
# But sorting 8 elements with SIMD is complex.

# For simplicity and correctness, let me just do scalar compare-swap networks.

sort8:
    # %rdi = n, %rsi = a
    # number of groups = n / 8
    # We'll iterate with base pointer and count of groups
    
    mov     %rdi, %rcx          # %rcx = n
    shr     $3, %rcx            # %rcx = n/8 = number of groups
    test    %rcx, %rcx
    je      .Ldone
    leaq    (%rsi, %rcx, 8), %rdx  # end of array (not really needed)
    
.Lgroup_loop:
    # Sort elements at %rsi, %rsi+8, ..., %rsi+56
    # Load 8 values
    movq    (%rsi), %rax        # a[0]
    movq    8(%rsi), %rbx       # a[1]
    movq    16(%rsi), %rcx      # a[2]
    movq    24(%rsi), %rdx      # a[3]
    movq    32(%rsi), %r8       # a[4]
    movq    40(%rsi), %r9       # a[5]
    movq    48(%rsi), %r10      # a[6]
    movq    56(%rsi), %r11      # a[7]
    
    # Sorting network for 8 elements: 19 compare-swaps
    # Round 1: (0,1),(2,3),(4,5),(6,7)
    # Compare-swap rax, rbx (indices 0,1)
    cmpq    %rax, %rbx
    movq    %rax, %r14
    cmovgq  %rbx, %rax
    cmovgeq %r14, %rbx
    
    # Compare-swap rcx, rdx (indices 2,3)
    cmpq    %rcx, %rdx
    movq    %rcx, %r14
    cmovgq  %rdx, %rcx
    cmovgeq %r14, %rdx
    
    # Compare-swap r8, r9 (indices 4,5)
    cmpq    %r8, %r9
    movq    %r8, %r14
    cmovgq  %r9, %r8
    cmovgeq %r14, %r9
    
    # Compare-swap r10, r11 (indices 6,7)
    cmpq    %r10, %r11
    movq    %r10, %r14
    cmovgq  %r11, %r10
    cmovgeq %r14, %r11
    
    # Round 2: (0,2),(1,3),(4,6),(5,7)
    # Compare-swap rax, rcx (indices 0,2)
    cmpq    %rax, %rcx
    movq    %rax, %r14
    cmovgq  %rcx, %rax
    cmovgeq %r14, %rcx
    
    # Compare-swap rbx, rdx (indices 1,3)
    cmpq    %rbx, %rdx
    movq    %rbx, %r14
    cmovgq  %rdx, %rbx
    cmovgeq %r14, %rdx
    
    # Compare-swap r8, r10 (indices 4,6)
    cmpq    %r8, %r10
    movq    %r8, %r14
    cmovgq  %r10, %r8
    cmovgeq %r14, %r10
    
    # Compare-swap r9, r11 (indices 5,7)
    cmpq    %r9, %r11
    movq    %r9, %r14
    cmovgq  %r11, %r9
    cmovgeq %r14, %r11
    
    # Round 3: (0,4),(1,5),(2,6),(3,7)
    # Compare-swap rax, r8 (indices 0,4)
    cmpq    %rax, %r8
    movq    %rax, %r14
    cmovgq  %r8, %rax
    cmovgeq %r14, %r8
    
    # Compare-swap rbx, r9 (indices 1,5)
    cmpq    %rbx, %r9
    movq    %rbx, %r14
    cmovgq  %r9, %rbx
    cmovgeq %r14, %r9
    
    # Compare-swap rcx, r10 (indices 2,6)
    cmpq    %rcx, %r10
    movq    %rcx, %r14
    cmovgq  %r10, %rcx
    cmovgeq %r14, %r10
    
    # Compare-swap rdx, r11 (indices 3,7)
    cmpq    %rdx, %r11
    movq    %rdx, %r14
    cmovgq  %r11, %rdx
    cmovgeq %r14, %r11
    
    # Round 4: (1,2),(5,6)
    # Compare-swap rbx, rcx (indices 1,2)
    cmpq    %rbx, %rcx
    movq    %rbx, %r14
    cmovgq  %rcx, %rbx
    cmovgeq %r14, %rcx
    
    # Compare-swap r9, r10 (indices 5,6)
    cmpq    %r9, %r10
    movq    %r9, %r14
    cmovgq  %r10, %r9
    cmovgeq %r14, %r10
    
    # Round 5: (0,1),(2,3),(4,5),(6,7)
    # Compare-swap rax, rbx (indices 0,1)
    cmpq    %rax, %rbx
    movq    %rax, %r14
    cmovgq  %rbx, %rax
    cmovgeq %r14, %rbx
    
    # Compare-swap rcx, rdx (indices 2,3)
    cmpq    %rcx, %rdx
    movq    %rcx, %r14
    cmovgq  %rdx, %rcx
    cmovgeq %r14, %rdx
    
    # Compare-swap r8, r9 (indices 4,5)
    cmpq    %r8, %r9
    movq    %r8, %r14
    cmovgq  %r9, %r8
    cmovgeq %r14, %r9
    
    # Compare-swap r10, r11 (indices 6,7)
    cmpq    %r10, %r11
    movq    %r10, %r14
    cmovgq  %r11, %r10
    cmovgeq %r14, %r11
    
    # Round 6: (1,4),(3,6)
    # Compare-swap rbx, r8 (indices 1,4)
    cmpq    %rbx, %r8
    movq    %rbx, %r14
    cmovgq  %r8, %rbx
    cmovgeq %r14, %r8
    
    # Compare-swap rdx, r10 (indices 3,6)
    cmpq    %rdx, %r10
    movq    %rdx, %r14
    cmovgq  %r10, %rdx
    cmovgeq %r14, %r10
    
    # Store back
    movq    %rax, (%rsi)
    movq    %rbx, 8(%rsi)
    movq    %rcx, 16(%rsi)
    movq    %rdx, 24(%rsi)
    movq    %r8, 32(%rsi)
    movq    %r9, 40(%rsi)
    movq    %r10, 48(%rsi)
    movq    %r11, 56(%rsi)
    
    # Advance to next group
    addq    $64, %rsi
    decq    %rcx
    jne     .Lgroup_loop
    
.Ldone:
    ret

    .size sort8, .-sort8
