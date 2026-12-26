# prefix_sum(long n, const long *a, long *out)
# x86-64, System V ABI, AT&T syntax, GNU assembler.
#
#   rdi = n, rsi = a, rdx = out
#   out[i] = a[0] + ... + a[i]   (64-bit signed)
#
# Strategy: the first (n & 7) elements are accumulated with a scalar loop,
# the remaining (8 * (n >> 3)) elements are processed 8 at a time with AVX2.
# For every group of 4 elements a local inclusive scan is performed with two
# "shift right by 1/2 lanes (zero filled) and add" steps; a running carry
# (broadcast to all 4 lanes) is then added to each block and updated with
# the total of the block.  The scan of a block is on the data path only,
# the carry between blocks forms a pure ADD chain of one cycle per block.

	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:

	movq	%rdi, %rcx		# rcx = n & 7  (scalar tail count)
	andq	$7, %rcx
	movq	%rdi, %r8
	shrq	$3, %r8			# r8 = n >> 3  (8-element blocks)
	xorl	%eax, %eax		# scalar running sum

# ---- scalar part: the first (n & 7) elements ---------------------------
	testq	%rcx, %rcx
	je	.Lvec_setup
.Ltail:
	addq	(%rsi), %rax
	movq	%rax, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rcx
	jne	.Ltail

# ---- vector part: 8 elements per iteration ----------------------------
.Lvec_setup:
	testq	%r8, %r8
	je	.Ldone

	movq	%rax, %xmm9
	vpbroadcastq	%xmm9, %ymm9	# ymm9 = [c,c,c,c]  (carry)
	vmovdqu	.Lmask1(%rip), %ymm6	# [0,-1,-1,-1]
	vmovdqu	.Lmask2(%rip), %ymm7	# [0, 0,-1,-1]

	.p2align 5
.Lloop:

	# ---- first group of 4: a[i+0..i+3] ---------------------------
	vmovdqu	(%rsi), %ymm0		# ymm0 = [x0,x1,x2,x3]
	vpermq	$0x90, %ymm0, %ymm1	#       [x0,x0,x1,x2]
	vpand	%ymm6, %ymm1, %ymm1	#       [ 0,x0,x1,x2]
	vpaddq	%ymm1, %ymm0, %ymm0	# t =   [x0,x0+x1,x1+x2,x2+x3]
	vpermq	$0x40, %ymm0, %ymm1	#       [t0,t0,t0,t1]
	vpand	%ymm7, %ymm1, %ymm1	#       [ 0, 0,t0,t1]
	vpaddq	%ymm1, %ymm0, %ymm0	# L =   local inclusive scan
	vpermq	$0xFF, %ymm0, %ymm1	# b =   [L3,L3,L3,L3]
	vpaddq	%ymm9, %ymm0, %ymm0	# out = L + carry
	vmovdqu	%ymm0, (%rdx)
	vpaddq	%ymm1, %ymm9, %ymm9	# carry += L3

	# ---- second group of 4: a[i+4..i+7] --------------------------
	vmovdqu	32(%rsi), %ymm2
	vpermq	$0x90, %ymm2, %ymm3
	vpand	%ymm6, %ymm3, %ymm3
	vpaddq	%ymm3, %ymm2, %ymm2
	vpermq	$0x40, %ymm2, %ymm3
	vpand	%ymm7, %ymm3, %ymm3
	vpaddq	%ymm3, %ymm2, %ymm2	# L
	vpermq	$0xFF, %ymm2, %ymm3	# b = [L3 x4]
	vpaddq	%ymm9, %ymm2, %ymm2	# out = L + carry
	vmovdqu	%ymm2, 32(%rdx)
	vpaddq	%ymm3, %ymm9, %ymm9	# carry += L3

	addq	$64, %rsi
	addq	$64, %rdx
	decq	%r8
	jne	.Lloop

.Ldone:
	ret
	.size	prefix_sum, .-prefix_sum

# ---- constants ----------------------------------------------------------
	.section	.rodata
	.align	32
.Lmask1:
	.quad	0, -1, -1, -1
.Lmask2:
	.quad	0, 0, -1, -1

	.section	.note.GNU-stack,"",@progbits
