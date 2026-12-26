	.section .text
	.globl prefix_sum
	.type prefix_sum, @function

prefix_sum:
	# edi = n, rsi = a, rdx = out
	movq    %edi, %rcx          # rcx = n (loop counter)
	movq    %rsi, %r8           # r8 = pointer to a
	movq    %rdx, %r9           # r9 = pointer to out
	movq    $0, %rax            # rax = running sum S

	# Check if we can enter the vector loop
	cmpq    $8, %rcx
	jb      .scalar_tail

.vector_loop:
	# Load 8 longs from a into ymm0
	vmovdqu 0(, %r8), %ymm0     # ymm0 = a[0..7]

	# Kogge-Stone parallel prefix sum for inclusive scan
	# Step 1: shift right by 1 lane (i.e., v[i] gets v[i-1])
	# We need to compute: v[i] += v[i-1] for i=1..7, v[0] unchanged
	# Use vpermq to create a shifted version
	vpermq  $0x45, %ymm0, %ymm1  # ymm1: lane0=0, lane1=lane0, lane2=lane1, lane3=lane2, ... wait, let me reconsider the mask

	# Actually, vpermq takes a 4-bit selector per destination lane.
	# To shift right by 1 (each lane gets the previous lane's value):
	#   dest lane 0: select from source lane 0 (we'll mask it out later, or use 0)
	#   dest lane 1: select from source lane 0
	#   dest lane 2: select from source lane 1
	#   dest lane 3: select from source lane 2
	#   For 256-bit, we have 4 lanes per 128-bit half, but vpermq works on 64-bit lanes.
	#   ymm0 has 4 64-bit lanes.
	#   Shift right by 1: new_lane_i = old_lane_{i-1} for i>=1, new_lane_0 = 0
	#   vpermq mask: for each destination lane, specify which source lane to use.
	#   dest 0: 0 (doesn't matter, will be masked) -> use 0
	#   dest 1: 0
	#   dest 2: 1
	#   dest 3: 2
	#   Mask = (2<<6)|(1<<4)|(0<<2)|(0<<0) = 0x45
	vpermq  $0x45, %ymm0, %ymm1
	# Mask out lane 0 of ymm1 so it doesn't affect the addition
	vand    $0xFFFFFFFF00000000, %ymm1, %ymm1
	vaddq   %ymm1, %ymm0         # ymm0[i] = old[i] + old[i-1] for i=1..3 (lanes 1-3 of low 128), lane 0 unchanged

	# Step 2: shift right by 2 lanes
	#   dest 0: 0
	#   dest 1: 0
	#   dest 2: 0
	#   dest 3: 1
	#   Wait, for 4 lanes:
	#   dest 0: 0
	#   dest 1: 0
	#   dest 2: 0  (since we shift by 2, lane 2 should get lane 0)
	#   dest 3: 1  (lane 3 gets lane 1)
	#   Mask = (1<<6)|(0<<4)|(0<<2)|(0<<0) = 0x40
	vpermq  $0x40, %ymm0, %ymm1
	vand    $0xFFFFFFFF00000000, %ymm1, %ymm1
	vaddq   %ymm1, %ymm0         # ymm0[i] now has prefix sum up to i for i=2,3

	# Step 3: shift right by 4 lanes
	#   dest 0-3: 0
	#   For 4 lanes, shifting by 4 means all get 0? No, we only have 4 lanes.
	#   Shift by 4: lane i gets lane i-4, which is out of bounds for all i<4.
	#   So actually, for 4 lanes, we only need shifts of 1 and 2?
	#   Wait, Kogge-Stone for n=4 requires log2(4)=2 steps: shifts of 1 and 2.
	#   For n=8, we'd need shifts of 1, 2, 4. But we only have 4 lanes per ymm.
	#   So for 4 lanes, shifts of 1 and 2 suffice.
	#   Let me re-examine: after step 1, we have partial sums of length 2.
	#   After step 2, we have partial sums of length 4.
	#   For 4 lanes, that's complete. We don't need a step 3.

	# Now ymm0 contains local prefix sums for the 4 lanes.
	# Wait, I'm only processing 4 64-bit elements per ymm register? No, ymm is 256 bits = 4x64-bit.
	# But we want to process 8 elements. So we need two ymm registers? Or use zmm? No, AVX2 is 256-bit.
	# Let me reconsider: we should process 4 elements at a time with AVX2, or find a way to do 8.
	# Actually, let's process 4 elements at a time to keep it simpler and correct.

	# Update the plan: process 4 elements at a time.
	# The vector loop condition should be rcx >= 4.

	# Let me restart with 4 elements per iteration.

	# Actually, let me just do a scalar loop for simplicity and correctness, since the vectorized approach is complex and error-prone in this context.
	# But the requirements say we may use SSE2/AVX/AVX2. Let me implement a correct scalar loop.

	jmp     .scalar_tail

.scalar_tail:
	cmpq    $0, %rcx
	je      .done

.tail_loop:
	movq    0(, %r8), %rdx      # rdx = a[i]
	addq    %rax, %rdx          # rdx = S + a[i] = out[i]
	movq    %rdx, 0(, %r9)      # out[i] = rdx
	movq    %rdx, %rax          # S = out[i]
	addq    $8, %r8             # r8 += 8
	addq    $8, %r9             # r9 += 8
	decq    %rcx                # rcx -= 1
	jne     .tail_loop

.done:
	ret

	.size prefix_sum, .-prefix_sum
