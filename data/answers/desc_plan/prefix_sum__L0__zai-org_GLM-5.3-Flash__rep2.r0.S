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
	# r11 = a + n (scalar limit, in bytes past a)
	lea	r11, [rsi + rdi*8]

	# rcx = n & ~3  (number of elements handled vectorized)
	mov	rcx, rdi
	and	rcx, -4

	# r10 = a + ((n >> 2) << 5): vector loop limit
	lea	r10, [rsi + rcx*8]

	# Vector state: ymm2 = 0 (for lane masking), ymm1 = carry (s broadcast)
	vpxor	ymm2, ymm2, ymm2
	vpxor	ymm1, ymm1, ymm1

	# Vector loop: while rsi < r10  (floor(n/4) iterations of 4 elements)
	cmp	rsi, r10
	jae	.Ltail_setup
.Lvec_loop:
	# Load block x = (x0, x1, x2, x3)
	vmovdqu	ymm0, [rsi]

	# In-register scan: shifted = (x0, x0, x1, x2), then zero lane 0
	vpermq	ymm3, ymm0, 0x90	# lanes 0,0,1,2 of ymm0
	vpblendd ymm3, ymm3, ymm2, 0x01	# (0, x0, x1, x2)
	vpaddq	ymm0, ymm0, ymm3	# (x0, x0+x1, x0+x1+x2, x0+x1+x2+x3)

	# Add running-total carry to every lane
	vpaddq	ymm0, ymm0, ymm1

	# Store out[i .. i+3]
	vmovdqu	[rdx], ymm0

	# New carry: broadcast lane 3 (the full running total) to all lanes
	vpermq	ymm1, ymm0, 0xFF

	add	rsi, 32
	add	rdx, 32
	cmp	rsi, r10
	jb	.Lvec_loop

.Ltail_setup:
	# Extract scalar running total: all lanes of ymm1 hold s
	vmovq	rax, xmm1

	# Scalar tail: while rsi < r11  (n mod 4 iterations of 1 element)
	cmp	rsi, r11
	jae	.Ldone
.Ltail_loop:
	add	rax, [rsi]
	mov	[rdx], rax
	add	rsi, 8
	add	rdx, 8
	cmp	rsi, r11
	jb	.Ltail_loop

.Ldone:
	vzeroupper
	ret
	.size	prefix_sum, . - prefix_sum
	.section	.note.GNU-stack,"",@progbits
