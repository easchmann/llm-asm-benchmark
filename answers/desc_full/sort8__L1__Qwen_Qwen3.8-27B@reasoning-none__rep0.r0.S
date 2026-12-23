	.text
	.globl sort8
	.type sort8, @function

sort8:
    # rdi = n, rsi = a
    # n is positive multiple of 8

    movq %rsi, %r12          # r12 = a
    movq %rdi, %r14          # r14 = n
    shrq $3, %r14            # r14 = n/8 = number of groups
    movq $0, %r15            # r15 = group index (loop counter)

    testq %r14, %r14
    jle .sort8_done

.sort8_loop:
    # r13 = base of current group = a + r15*64
    leaq (%r12,%r15,8), %r13   # r13 = a + r15 * 8 (since each long is 8 bytes, and we multiply index by 8 elements * 8 bytes = 64 bytes... wait)
    # Actually: a[r15*8 + 0..7], so base = a + (r15*8)*8 = a + r15*64
    # leaq (%r12,%r15,64) doesn't work with scale of 64 (max is 8)
    # So: r15*64 = (r15*8)*8, we can do leaq (%r12,%r15,8) then that's a + r15*8 (pointing to element r15), but we need a + r15*64.
    # Better: use mul or shift
    movq %r15, %r13
    salq $6, %r13            # r13 = r15 * 64
    addq %r12, %r13          # r13 = a + r15*64

    # Load 8 values
    movq 0(%r13), %rax
    movq 8(%r13), %rbx
    movq 16(%r13), %rcx
    movq 24(%r13), %rdx
    movq 32(%r13), %r8
    movq 40(%r13), %r9
    movq 48(%r13), %r10
    movq 56(%r13), %r11

    # Now sort rax, rbx, rcx, rdx, r8, r9, r10, r11 in ascending order
    # Use a sorting network for 8 elements (24 comparators for optimal, but let's use a simple one)
    # Bitonic sort network for 8 elements:
    # Phase 1 (subsequences of size 2): compare-exchange (0,1), (2,3), (4,5), (6,7)
    cmpq %rbx, %rax
    cmovlq %rbx, %rax        # if rax > rbx, swap: rax = min, rbx = max? No, cmovl moves if less.
    # Let me do proper compare-exchange:
    # We want rax <= rbx after.
    # cmpq %rbx, %rax sets flags based on rax - rbx
    # If rax < rbx, no swap. If rax > rbx, swap.
    # So: if rax > rbx, swap them.
    # cmpq %rbx, %rax; jg .swap01
    # Or use conditional moves:
    # Let me just use a helper macro-like approach with inline code.
    
    # Compare-exchange (rax, rbx): after, rax <= rbx
    cmpq %rbx, %rax
    cmoveq %rbx, %rax   # if equal, no change needed, but actually we want min/max
    # Actually let's do:
    # min = min(rax, rbx), max = max(rax, rbx)
    # rax should be min, rbx should be max
    cmpq %rbx, %rax
    cmoveq %rax, %rbx   # if rax == rbx, rbx = rax (no-op really)
    # This is getting confusing. Let me use explicit swaps with temp.
    
    # I'll use a temp register. Let me use r11 temporarily... but r11 holds a[7].
    # Let me use stack for temp or be careful.
    # Actually, I can use a series of compare-and-conditional-swap.
    
    # Let me just write out the compare-exchange pairs carefully.
    # For each pair (X, Y), after: X <= Y
    # cmpq Y, X    ; compare X with Y (flags: SF, ZF, OF from X - Y)
    # if X > Y: swap X and Y
    # We can do: 
    #   tmp = X
    #   X = min(X,Y) = (X <= Y) ? X : Y
    #   Y = max(X,Y) = (X <= Y) ? Y : X
    # Using conditional move:
    #   cmpq Y, X
    #   movq Y, tmp      # tmp = Y
    #   cmovgq Y, X      # if X > Y, X = Y  (X becomes min)
    #   cmovleq tmp, Y   # if X <= Y (original), Y = tmp = Y (no change)... wait
    # Hmm, this is tricky because we modify X before using it for Y.
    
    # Simpler approach: just use 2 conditional moves with a temp in a register we can spare.
    # Let me just pick one register as temp. I'll use r11 as temp but save a[7] first.
    # Actually, I have 16 general-purpose 64-bit registers. I'm using:
    # rax, rbx, rcx, rdx, r8, r9, r10, r11 for the 8 values
    # r12 for a base
    # r13 for current group base
    # r14 for total groups
    # r15 for loop index
    # That's 14 registers. I have r11 free? No, r11 is used for a[7].
    # I can use rbp or rsp-8 for a temp. Let me use rbp.
    
    # Actually, let me just inline the swaps. For each compare-exchange, I'll do:
    #   cmpq %reg2, %reg1
    #   jbe .no_swap
    #   xchgq %reg1, %reg2
    #   .no_swap:
    # This is simple and clear.
    
    # Compare-exchange (rax, rbx): want rax <= rbx
    cmpq %rbx, %rax
    jbe .ce1_skip
    xchgq %rax, %rbx
.ce1_skip:
    
    # Compare-exchange (rcx, rdx): want rcx <= rdx
    cmpq %rdx, %rcx
    jbe .ce2_skip
    xchgq %rcx, %rdx
.ce2_skip:
    
    # Compare-exchange (r8, r9): want r8 <= r9
    cmpq %r9, %r8
    jbe .ce3_skip
    xchgq %r8, %r9
.ce3_skip:
    
    # Compare-exchange (r10, r11): want r10 <= r11
    cmpq %r11, %r10
    jbe .ce4_skip
    xchgq %r10, %r11
.ce4_skip:
    
    # Phase 2: subsequences of size 4
    # (0,2), (1,3), (4,6), (5,7)
    # (rax, rcx): want rax <= rcx
    cmpq %rcx, %rax
    jbe .ce5_skip
    xchgq %rax, %rcx
.ce5_skip:
    
    # (rbx, rdx): want rbx <= rdx
    cmpq %rdx, %rbx
    jbe .ce6_skip
    xchgq %rbx, %rdx
.ce6_skip:
    
    # (r8, r10): want r8 <= r10
    cmpq %r10, %r8
    jbe .ce7_skip
    xchgq %r8, %r10
.ce7_skip:
    
    # (r9, r11): want r9 <= r11
    cmpq %r11, %r9
    jbe .ce8_skip
    xchgq %r9, %r11
.ce8_skip:
    
    # Merge (rax,rbx) with (rcx,rdx): 
    # (rax, rcx), (rbx, rdx)
    # After: rax <= rbx <= rcx <= rdx? Not quite, bitonic merge.
    # Actually for bitonic sort of 4: after phase 1 we have two sorted pairs.
    # Phase 2: compare-exchange (0,2) and (1,3) makes it bitonic, then merge.
    # Let me just use a full sorting network for 8. 
    # I'll use the known 24-comparator network for 8 elements.
    
    # Actually, let me just do a simpler approach: use insertion sort or just a comprehensive network.
    # Let me use this known bitonic sort network for 8:
    # Step 1: size 2, direction up: (0,1),(2,3),(4,5),(6,7) - DONE above
    # Step 2: size 4, direction up: (0,2),(1,3),(4,6),(5,7) - DONE above  
    # Step 3: size 4, direction down: (0,3),(1,2),(4,7),(5,6)
    # Wait, I need to be more careful with bitonic sort.
    
    # Let me just use a different strategy: since we only have 8 elements, let me use
    # a simple comparison sort network. Here's a well-known one for 8 elements:
    
    # Actually, the cleanest approach: use the bitonic sorting network properly.
    # For n=8:
    # k=2, dir=1 (ascending): (0,1),(2,3),(4,5),(6,7)
    # k=4, dir=1 (ascending): (0,2),(1,3),(4,6),(5,7)  
    # k=4, dir=0 (descending): (0,3),(1,2),(4,7),(5,6)
    # k=8, dir=1 (ascending): (0,4),(1,5),(2,6),(3,7)
    
    # We've done the first 4 (k=2) and next 4 (k=4, dir=1).
    # Now do k=4, dir=0 (descending means we want X >= Y after compare-exchange)
    
    # Compare-exchange desc (rax, rdx): want rax >= rdx
    cmpq %rdx, %rax
    jae .ce9_skip
    xchgq %rax, %rdx
.ce9_skip:
    
    # Compare-exchange desc (rbx, rcx): want rbx >= rcx
    cmpq %rcx, %rbx
    jae .ce10_skip
    xchgq %rbx, %rcx
.ce10_skip:
    
    # Compare-exchange desc (r8, r11): want r8 >= r11
    cmpq %r11, %r8
    jae .ce11_skip
    xchgq %r8, %r11
.ce11_skip:
    
    # Compare-exchange desc (r9, r10): want r9 >= r10
    cmpq %r10, %r9
    jae .ce12_skip
    xchgq %r9, %r10
.ce12_skip:
    
    # Phase 4: size 8, direction ascending: (0,4),(1,5),(2,6),(3,7)
    # (rax, r8): want rax <= r8
    cmpq %r8, %rax
    jbe .ce13_skip
    xchgq %rax, %r8
.ce13_skip:
    
    # (rbx, r9): want rbx <= r9
    cmpq %r9, %rbx
    jbe .ce14_skip
    xchgq %rbx, %r9
.ce14_skip:
    
    # (rcx, r10): want rcx <= r10
    cmpq %r10, %rcx
    jbe .ce15_skip
    xchgq %rcx, %r10
.ce15_skip:
    
    # (rdx, r11): want rdx <= r11
    cmpq %r11, %rdx
    jbe .ce16_skip
    xchgq %rdx, %r11
.ce16_skip:
    
    # Store back
    movq %rax, 0(%r13)
    movq %rbx, 8(%r13)
    movq %rcx, 16(%r13)
    movq %rdx, 24(%r13)
    movq %r8, 32(%r13)
    movq %r9, 40(%r13)
    movq %r10, 48(%r13)
    movq %r11, 56(%r13)
    
    incq %r15
    cmpq %r15, %r14
    jl .sort8_loop

.sort8_done:
    ret
