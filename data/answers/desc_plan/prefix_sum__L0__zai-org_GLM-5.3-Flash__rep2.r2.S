# void prefix_sum(long n, const long *a, long *out)
# GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
# rdi = n (>= 1), rsi = a, rdx = out (dest, does not overlap a).
#
# Processes 4-element blocks with AVX2 using an in-register inclusive
# scan plus a broadcast carry (running total) in all lanes of ymm1;
# the remaining n mod 4 elements are handled with a scalar loop.

	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	# r11 = a + n  (scalar limit, in bytes past a)
	leaq	(%rsi,%rdi,8), %r11

	# rcx = n & ~3  (number of elements handled vectorized)
	movq	%rdi, %rcx
	andq	$-4, %rcx

	# r10 = a + (n & ~3)*8 : vector loop limit
	leaq	(%rsi,%rcx,8), %r10

	# Vector state: ymm2 = 0 (for lane masking), ymm1 = carry (s broadcast)
	vpxor	%ymm2, %ymm2, %ymm2
	vpxor	%ymm1, %ymm1, %ymm1

	# Vector loop: while rsi < r10  (floor(n/4) iterations of 4 elements)
	cmpq	%r10, %rsi
	jae	.Ltail_setup
.Lvec_loop:
	# Load block x = (x0, x1, x2, x3)
	vmovdqu	(%rsi), %ymm0

	# In-register scan: shifted = (x0, x0, x1, x2), then zero qword lane 0.
	# vpblendd blends at 32-bit granularity; on the 256-bit form each bit
	# of the immediate controls one 32-bit element, so $0x03 (elements 0
	# and 1) zeroes the ENTIRE low 64-bit lane.
	vpermq	$0x90, %ymm0, %ymm3		# lanes (0,0,1,2) of ymm0
	vpblendd $0x03, %ymm2, %ymm3, %ymm3	# (0, x0, x1, x2)
	vpaddq	%ymm3, %ymm0, %ymm0		# (x0, x0+x1, x0+x1+x2, x0+x1+x2+x3)

	# Add running-total carry to every lane
	vpaddq	%ymm1, %ymm0, %ymm0

	# Store out[i .. i+3]
	vmovdqu	%ymm0, (%rdx)

	# New carry: broadcast lane 3 (the full running total) to all lanes
	vpermq	$0xFF, %ymm0, %ymm1

	addq	$32, %rsi
	addq	$32, %rdx
	cmpq	%r10, %rsi
	jb	.Lvec_loop

.Ltail_setup:
	# Extract scalar running total: all lanes of ymm1 hold s
	vmovq	%xmm1, %rax

	# Scalar tail: while rsi < r11  (n mod 4 iterations of 1 element)
	cmpq	%r11, %rsi
	jae	.Ldone
.Ltail_loop:
	addq	(%rsi), %rax
	movq	%rax, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	cmpq	%r11, %rsi
	jb	.Ltail_loop

.Ldone:
	vzeroupper
	ret
	.size	prefix_sum, . - prefix_sum
	.section	.note.GNU-stack,"",@progbits
