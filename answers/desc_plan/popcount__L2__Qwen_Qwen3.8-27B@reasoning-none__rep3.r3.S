	.text
	.globl popcount
	.type popcount, @function

popcount:
	# Arguments (System V AMD64 ABI):
	#   %rdi = n
	#   %rsi = a (const unsigned long *)
	#   %rdx = counts (long *)

	# Save callee-saved registers we will clobber
	pushq   %rbx
	pushq   %r12
	pushq   %r13

	# Set up base pointers
	movq    %rsi, %r12        # r12 = a
	movq    %rdx, %r13        # r13 = counts

	# Compute number of 4-element (32-byte) blocks
	movq    %rdi, %rcx
	shrq    $2, %rcx          # rcx = n / 4

	# If no full 4-element chunks, skip to tail
	testq   %rcx, %rcx
	jz      .Ltail

.Lvec_loop:
	# Load 4 x 64-bit from a
	vmovdqu (%r12), %ymm0

	# Step 1: count2 = x - ((x >> 1) & 0x5555555555555555)
	vpsrlq  $1, %ymm0, %ymm1
	vpand   $0x5555555555555555, %ymm1, %ymm1
	vpsubq  %ymm1, %ymm0, %ymm0

	# Step 2: count4 = (count2 & 0x3333333333333333) + ((count2 >> 2) & 0x3333333333333333)
	vpsrlq  $2, %ymm0, %ymm1
	vpand   $0x3333333333333333, %ymm1, %ymm1
	vpand   $0x3333333333333333, %ymm0, %ymm0
	vpaddq  %ymm1, %ymm0, %ymm0

	# Step 3: count8 = (count4 + (count4 >> 4)) & 0x0F0F0F0F0F0F0F0F
	vpsrlq  $4, %ymm0, %ymm1
	vpaddq  %ymm1, %ymm0, %ymm0
	vpand   $0x0F0F0F0F0F0F0F0F, %ymm0, %ymm0

	# Step 4: Horizontal sum of the four 4-bit values in each 64-bit lane
	# After step 3, each 64-bit lane has 16 nibbles, each holding a 4-bit popcount.
	# Sum them by successive shifts and adds within each 64-bit lane.
	#
	# y0 = y0 + (y0 >> 4)   -> each byte has sum of 2 nibbles (max 30)
	# y0 = y0 + (y0 >> 8)   -> each 16-bit word has sum of 4 nibbles (max 60)
	# y0 = y0 + (y0 >> 16)  -> each 32-bit word has sum of 8 nibbles (max 120)
	# y0 = y0 + (y0 >> 32)  -> each 64-bit lane has total popcount (max 240)

	vpsrlq  $4, %ymm0, %ymm1
	vpaddq  %ymm1, %ymm0, %ymm0

	vpsrlq  $8, %ymm0, %ymm1
	vpaddq  %ymm1, %ymm0, %ymm0

	vpsrlq  $16, %ymm0, %ymm1
	vpaddq  %ymm1, %ymm0, %ymm0

	vpsrlq  $32, %ymm0, %ymm1
	vpaddq  %ymm1, %ymm0, %ymm0

	# Now ymm0 has the popcount in the low 32 bits of each 64-bit lane.
	# Store 4 results (each as 64-bit, high 32 bits are zero)
	vmovdqu %ymm0, (%r13)

	# Advance pointers and decrement counter
	addq    $32, %r12
	addq    $32, %r13
	decq    %rcx
	jne     .Lvec_loop

.Ltail:
	# Remaining elements = n % 4
	movq    %rdi, %rax
	andq    $3, %rax

	testq   %rax, %rax
	jz      .Ldone

.Ltail_loop:
		movq    (%r12), %rbx
		popcntq %rbx, %rbx
		movq    %rbx, (%r13)
		addq    $8, %r12
		addq    $8, %r13
		decq    %rax
		jne     .Ltail_loop

.Ldone:
	# Restore callee-saved registers
	popq    %r13
	popq    %r12
	popq    %rbx
	ret

	.size popcount, .-popcount
