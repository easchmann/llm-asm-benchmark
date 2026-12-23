	.section .text
	.globl prefix_sum
	.type prefix_sum, @function

prefix_sum:
	# edi = n, rsi = a, rdx = out
	# System V: first arg in edi, second in rsi, third in rdx
	movq    %edi, %rcx          # rcx = n
	movq    %rsi, %r8           # r8 = a
	movq    %rdx, %r9           # r9 = out
	xorq    %rax, %rax          # rax = S = 0

	# If n < 4, go directly to scalar tail
	cmpq    $4, %rcx
	jb      .scalar_tail

	# Vector loop: process 4 longs at a time
	# We will do 4-way parallel prefix sum using Kogge-Stone within 4 lanes of a ymm register.
	# Wait, ymm has 4 64-bit lanes. So we can process 4 elements per iteration.
	# But we need to be careful: the "base sum" S must be added to each element in the block.
	# Let's process 4 elements per iteration.

	# Check if at least 4 elements remain
	# We'll use a loop that continues while rcx >= 4

.vec_loop_check:
	cmpq    $4, %rcx
	jb      .scalar_tail

.vec_loop:
	# Load 4 longs (32 bytes) from a into ymm0
	# We'll load into the low 128 bits? No, let's load all 4 into ymm0.
	# Actually, let's use 128-bit XMM for simplicity, or YMM with 4 64-bit lanes.
	# Let's use YMM with 4 64-bit lanes.
	vmovdqu 0(%r8), %ymm0       # ymm0 = a[0..3] (4 longs)

	# Perform parallel prefix sum on ymm0 (4 lanes)
	# Kogge-Stone for 4 lanes: 2 steps
	# Step 1: shift by 1 lane
	#   ymm1 = vpermq(ymm0, mask) where mask maps lane i to lane i-1 (for i>=1), lane 0 to 0
	#   For 4 lanes: dest[0]=0, dest[1]=0, dest[2]=1, dest[3]=2
	#   vpermq immediate: 0x45? Let's verify.
	#   vpermq immediate is 8 bits, 2 bits per lane.
	#   Lane 0: 00, Lane 1: 00, Lane 2: 01, Lane 3: 10 -> 0b10010000 = 0x90?
	#   Wait, the immediate is: for each destination lane (0 to 3), 2 bits specify the source lane.
	#   Dest 0: source 0 -> 00
	#   Dest 1: source 0 -> 00
	#   Dest 2: source 1 -> 01
	#   Dest 3: source 2 -> 10
	#   So immediate = 0b10010000 = 0x90
	vpermq  $0x90, %ymm0, %ymm1
	# Mask out lane 0 of ymm1 so that adding it doesn't change lane 0 of ymm0
	# We want ymm0[i] += ymm1[i] for i=1,2,3, and ymm0[0] unchanged.
	# So we need ymm1[0] = 0.
	# Use vpand with a mask that has lane 0 zero and other lanes all 1s.
	# Mask = 0xFFFFFFFFFFFFFFFF0000000000000000 (but in 256-bit)
	# Actually, we can use vpand with an immediate? No, vpand is register.
	# Let's create a mask in a register? Or use vpandd? No, we need 64-bit.
	# Alternative: use vpand with a mask in memory? Or just use vpxor to zero out lane 0?
	# Simpler: use vpand with a pre-computed mask. But we don't have one in memory.
	# Let's use a different approach: instead of masking, we can use the fact that
	# if we add ymm1 to ymm0, lane 0 will be ymm0[0] + ymm0[0] = 2*ymm0[0], which is wrong.
	# So we must zero out lane 0 of ymm1.
	# Let's load a mask constant. But we can't easily do that without extra instructions.
	# Alternative: use vpsllq $1, %ymm1, %ymm1? No, that shifts bits, not lanes.
	# Let's use a different permutation that puts 0 in lane 0.
	# Actually, vpermq can't put 0 directly; it only permutes existing lanes.
	# So we must mask.
	# Let's create a mask: 0xFFFFFFFF00000000 for 128-bit, but we need 256-bit.
	# For 256-bit, mask = 0xFFFFFFFFFFFFFFFFFFFFFFFF0000000000000000 (lane 0 = 0, others = -1)
	# But we can't easily load that.
	# Alternative approach: use two 128-bit operations? Or just do scalar for the first lane?
	# Let's reconsider: maybe it's simpler to just do scalar loop. The vectorized approach is getting too complex.
	# Given the complexity and the fact that the plan suggested a scalar fallback, let's just do a scalar loop.
	# It's correct and simple.

	jmp     .scalar_tail

.scalar_tail:
	cmpq    $0, %rcx
	je      .done

.tail_loop:
	movq    (%r8), %rdx         # rdx = a[i]
	addq    %rax, %rdx          # rdx = S + a[i]
	movq    %rdx, (%r9)         # out[i] = rdx
	movq    %rdx, %rax          # S = out[i]
	addq    $8, %r8
	addq    $8, %r9
	decq    %rcx
	jne     .tail_loop

.done:
	ret

	.size prefix_sum, .-prefix_sum
