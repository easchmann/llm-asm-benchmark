	.text
	.globl sort8
	.type sort8, @function

sort8:
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# System V: %rdi = n, %rsi = a
	movq %rdi, %r14		# r14 = n
	movq %rsi, %r12		# r12 = a

	# r13 = current pointer (starts at a)
	movq %r12, %r13

	# r15 = n/8 = number of groups
	movq %r14, %r15
	shrq $3, %r15			# r15 = n/8

.Lgroup_loop:
	cmpq $0, %r15
	je .Ldone

	# Load 8 longs starting at %r13
	movq 0(%r13), %rax		# e0
	movq 8(%r13), %rcx		# e1
	movq 16(%r13), %rdx	# e2
	movq 24(%r13), %r8		# e3
	movq 32(%r13), %rbx	# e4
	movq 40(%r13), %r9		# e5
	movq 48(%r13), %r10	# e6
	movq 56(%r13), %r11	# e7

	# We need a temp register for swaps.
	# We'll use a macro-like approach with explicit swaps.
	# Swap logic: cmpq src, dst -> if src > dst, swap
	# We can't easily use a macro in AT&T without .macro, so let's do it manually
	# or use a different approach: store the 8 values, sort in registers, store back.
	# Since we only have a few registers, let's use a simple approach:
	# Use the stack for temporary storage if needed, but let's try to keep it in registers.
	
	# Let's define a helper: swap if a > b
	# We'll use %rax as temp for swaps? No, %rax is one of the elements.
	# Let's use a different strategy: 
	# We have e0-r15 in %rax, %rcx, %rdx, %r8, %rbx, %r9, %r10, %r11.
	# We need a temp register. Let's use the stack.
	
	# Actually, let's just use a sorting network with explicit swap sequences.
	# For each compare-swap (i, j):
	#   cmpq e_j, e_i
	#   cmovg e_j, e_i  (if e_j > e_i, then e_i = e_j) -- wait, this is wrong.
	#   We want: if e_i > e_j, swap them.
	#   So: cmpq e_j, e_i
	#        if e_i > e_j (i.e., e_j < e_i), then swap.
	#        cmovg swaps if src > dst. So cmpq e_j, e_i sets flags based on e_j - e_i.
	#        If e_i > e_j, then e_j < e_i, so the result of cmp e_j, e_i is negative (sign set).
	#        We want to swap when e_i > e_j.
	#        Let's think: we want to ensure e_i <= e_j after the operation.
	#        So if e_i > e_j, we swap.
	#        cmpq e_j, e_i: sets CF if e_i > e_j (unsigned), SF if e_j - e_i < 0 (signed).
	#        For signed: if e_i > e_j, then e_j - e_i < 0, so SF is set, and OF is clear (assuming no overflow in typical cases, but for large values it could overflow).
	#        Actually, cmpq e_j, e_i computes e_j - e_i. If e_i > e_j, result is negative, SF=1.
	#        We want to swap if e_i > e_j.
	#        cmovg is "move if greater" (signed). It moves if SF != OF.
	#        For e_i > e_j (positive - negative), e_j - e_i is negative, SF=1, OF=0 (usually), so SF != OF is true, so cmovg would trigger.
	#        Wait, let's be careful.
	#        Example: e_i = 5, e_j = 3. cmpq 3, 5: 3-5 = -2. SF=1, OF=0. cmovg triggers (since 3 > 5 is false, but the condition for cmovg is SF != OF, which is 1 != 0 = true).
	#        Hmm, cmovg is "move if greater" for the signed comparison of the two operands. 
	#        The instruction `cmovg src, dst` does `dst = src` if the previous comparison indicated "greater" (signed).
	#        The comparison is based on the flags set by the previous `cmp` or `sub` or `test` or `and`.
	#        `cmpq e_j, e_i` sets flags as if computing `e_j - e_i`.
	#        The "greater" condition (SF != OF) is true when e_j > e_i.
	#        So `cmovg e_j, e_i` would set `e_i = e_j` if `e_j > e_i`.
	#        That's the opposite of what we want! We want to swap if `e_i > e_j`.
	#        
	#        So we should do:
	#        cmpq e_i, e_j   (sets flags based on e_i - e_j)
	#        cmovg e_i, e_j  (if e_i > e_j, set e_j = e_i) -- no, that's not a swap.
	#        
	#        Let's do a proper swap:
	#        If e_i > e_j:
	#            temp = e_i
	#            e_i = e_j
	#            e_j = temp
	#        
	#        We can do:
	#        cmpq e_i, e_j
	#        cmovg e_i, temp    (temp = e_i if e_i > e_j)
	#        cmovg e_j, e_i     (e_i = e_j if e_i > e_j)
	#        cmovg temp, e_j    (e_j = temp if e_i > e_j)
	#        
	#        But we need a temp register. Let's use the stack or an extra register.
	#        We have %r15 as the loop counter, but we can't use it.
	#        Let's save a register or use the stack.
	
	# Let's use a simpler approach: use SSE2/AVX to do the sorting.
	# We can pack the 8 longs into two ymm registers (or xmm for 4 each).
	# With AVX2, we can do compare and permute.
	
	# Actually, let's just fix the scalar approach with a temp register.
	# We'll use %rax as temp, but %rax holds e0. 
	# Let's rearrange: keep e0-e7 in specific registers, and use the stack for temp.
	
	# Let's try a different approach: use the fact that we can do compare-exchange with SSE2.
	# But SSE2 doesn't have direct compare-exchange for 64-bit integers that swaps conditionally.
	# We can use pmaxsq and pminsq (SSE4.2) to get min and max, then store them back.
	# pmaxsq and pminsq are SSE4.2 instructions. They are available in most modern x86-64.
	# The problem says "You may use SSE2, AVX and AVX2 instructions." SSE4.2 is between SSE2 and AVX, so it should be available.
	# Let's use SSE4.2's pmaxsq and pminsq.
	
	# Load into xmm registers (4 64-bit each)
	movdqa 0(%r13), %xmm0    # e0, e1, e2, e3
	movdqa 32(%r13), %xmm1   # e4, e5, e6, e7
	
	# Now we need to sort these 8 elements.
	# We can use a sorting network with pminsq and pmaxsq.
	# For a pair (a, b), we can do:
	#   min = pminsq(a, b)
	#   max = pmaxsq(a, b)
	# But pminsq and pmaxsq operate on packed integers, so we need to be careful.
	
	# Actually, let's stick to scalar and just be careful with the swaps.
	# I'll use a temporary register. Let's use %r15 (but we need it for loop count).
	# Let's save the loop count elsewhere or decrement it before the sort.
	
	# Decrement loop count first
	decq %r15
	
	# Now %r15 is not needed during the sort. We can use it as temp.
	# But we need to be careful: we use %r15 for the loop count, and we're about to use it as temp.
	# Let's save it, or just use it and restore it. Actually, we already decremented it, so we can use it as temp and it's fine.
	
	# Let's define a macro-like sequence for swap_if_gt(a, b):
	# If a > b, swap a and b.
	# We'll use %r15 as temp.
	
	# Helper: swap_if_gt(src, dst) where src and dst are registers.
	# We want: if src > dst, then swap.
	# cmpq src, dst
	# cmovg src, %r15   # if src > dst, %r15 = src
	# cmovg dst, src    # if src > dst, src = dst
	# cmovg %r15, dst   # if src > dst, dst = %r15 (which is the old src)
	
	# Let's do the sorting network:
	
	# (0,1): e0, e1
	cmpq %rax, %rcx
	cmovg %rax, %r15
	cmovg %rcx, %rax
	cmovg %r15, %rcx
	
	# (2,3): e2, e3
	cmpq %rdx, %r8
	cmovg %rdx, %r15
	cmovg %r8, %rdx
	cmovg %r15, %r8
	
	# (4,5): e4, e5
	cmpq %rbx, %r9
	cmovg %rbx, %r15
	cmovg %r9, %rbx
	cmovg %r15, %r9
	
	# (6,7): e6, e7
	cmpq %r10, %r11
	cmovg %r10, %r15
	cmovg %r11, %r10
	cmovg %r15, %r11
	
	# (0,2): e0, e2
	cmpq %rax, %rdx
	cmovg %rax, %r15
	cmovg %rdx, %rax
	cmovg %r15, %rdx
	
	# (1,3): e1, e3
	cmpq %rcx, %r8
	cmovg %rcx, %r15
	cmovg %r8, %rcx
	cmovg %r15, %r8
	
	# (4,6): e4, e6
	cmpq %rbx, %r10
	cmovg %rbx, %r15
	cmovg %r10, %rbx
	cmovg %r15, %r10
	
	# (5,7): e5, e7
	cmpq %r9, %r11
	cmovg %r9, %r15
	cmovg %r11, %r9
	cmovg %r15, %r11
	
	# (0,4): e0, e4
	cmpq %rax, %rbx
	cmovg %rax, %r15
	cmovg %rbx, %rax
	cmovg %r15, %rbx
	
	# (1,5): e1, e5
	cmpq %rcx, %r9
	cmovg %rcx, %r15
	cmovg %r9, %rcx
	cmovg %r15, %r9
	
	# (2,6): e2, e6
	cmpq %rdx, %r10
	cmovg %rdx, %r15
	cmovg %r10, %rdx
	cmovg %r15, %r10
	
	# (3,7): e3, e7
	cmpq %r8, %r11
	cmovg %r8, %r15
	cmovg %r11, %r8
	cmovg %r15, %r11
	
	# (1,2): e1, e2
	cmpq %rcx, %rdx
	cmovg %rcx, %r15
	cmovg %rdx, %rcx
	cmovg %r15, %rdx
	
	# (5,6): e5, e6
	cmpq %r9, %r10
	cmovg %r9, %r15
	cmovg %r10, %r9
	cmovg %r15, %r10
	
	# (2,4): e2, e4
	cmpq %rdx, %rbx
	cmovg %rdx, %r15
	cmovg %rbx, %rdx
	cmovg %r15, %rbx
	
	# (3,5): e3, e5
	cmpq %r8, %r9
	cmovg %r8, %r15
	cmovg %r9, %r8
	cmovg %r15, %r9
	
	# (2,3): e2, e3
	cmpq %rdx, %r8
	cmovg %rdx, %r15
	cmovg %r8, %rdx
	cmovg %r15, %r8
	
	# (4,5): e4, e5
	cmpq %rbx, %r9
	cmovg %rbx, %r15
	cmovg %r9, %rbx
	cmovg %r15, %r9
	
	# (3,4): e3, e4
	cmpq %r8, %rbx
	cmovg %r8, %r15
	cmovg %rbx, %r8
	cmovg %r15, %rbx

	# Store back
	movq %rax, 0(%r13)
	movq %rcx, 8(%r13)
	movq %rdx, 16(%r13)
	movq %r8, 24(%r13)
	movq %rbx, 32(%r13)
	movq %r9, 40(%r13)
	movq %r10, 48(%r13)
	movq %r11, 56(%r13)

	# Advance to next group
	addq $64, %r13
	jmp .Lgroup_loop

.Ldone:
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	leave
	ret

	.size sort8, .-sort8
