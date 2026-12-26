	.text
	.globl	sort8
	.type	sort8, @function

# void sort8(long n, long *a)
# RDI = n, RSI = a
sort8:
	testq	%rdi, %rdi
	jle	.Lreturn

	# Process only complete groups of eight elements.
	movq	%rdi, %rax
	andq	$-8, %rax
	jz	.Lreturn
	leaq	(%rsi,%rax,8), %rdx	# end of complete-group region

.Lgroup:
	vmovdqu	(%rsi), %ymm0		# elements 0..3
	vmovdqu	32(%rsi), %ymm1		# elements 4..7

	# Stage 1, adjacent pairs:
	# (0,1) A, (2,3) D, (4,5) A, (6,7) D.
	vpermq	$0xb1, %ymm0, %ymm2	# lane order 1,0,3,2
	vpermq	$0xb1, %ymm1, %ymm3
	vpcmpgtq	%ymm2, %ymm0, %ymm4
	vpcmpgtq	%ymm3, %ymm1, %ymm5
	vpxor	.Lrole_initial(%rip), %ymm4, %ymm4
	vpxor	.Lrole_initial(%rip), %ymm5, %ymm5
	vpblendvb	%ymm4, %ymm2, %ymm0, %ymm0
	vpblendvb	%ymm5, %ymm3, %ymm1, %ymm1

	# Stage 2, distance two:
	# (0,2),(1,3) A and (4,6),(5,7) D.
	vpermq	$0x4e, %ymm0, %ymm2	# lane order 2,3,0,1
	vpermq	$0x4e, %ymm1, %ymm3
	vpcmpgtq	%ymm2, %ymm0, %ymm4
	vpcmpgtq	%ymm3, %ymm1, %ymm5
	vpxor	.Lrole_far_asc(%rip), %ymm4, %ymm4
	vpxor	.Lrole_far_desc(%rip), %ymm5, %ymm5
	vpblendvb	%ymm4, %ymm2, %ymm0, %ymm0
	vpblendvb	%ymm5, %ymm3, %ymm1, %ymm1

	# Stage 3, adjacent pairs:
	# elements 0..3 ascending, elements 4..7 descending.
	vpermq	$0xb1, %ymm0, %ymm2
	vpermq	$0xb1, %ymm1, %ymm3
	vpcmpgtq	%ymm2, %ymm0, %ymm4
	vpcmpgtq	%ymm3, %ymm1, %ymm5
	vpxor	.Lrole_near_asc(%rip), %ymm4, %ymm4
	vpxor	.Lrole_near_desc(%rip), %ymm5, %ymm5
	vpblendvb	%ymm4, %ymm2, %ymm0, %ymm0
	vpblendvb	%ymm5, %ymm3, %ymm1, %ymm1

	# Stage 4, distance four, all comparators ascending.
	# Form both partners before overwriting either data vector.
	vmovdqa	%ymm1, %ymm2
	vmovdqa	%ymm0, %ymm3
	vpcmpgtq	%ymm2, %ymm0, %ymm4
	vpcmpgtq	%ymm3, %ymm1, %ymm5
	# The low half takes minima, so its comparison mask is used directly.
	# The high half takes maxima, so invert its selection mask.
	vpxor	.Lall_ones(%rip), %ymm5, %ymm5
	vpblendvb	%ymm4, %ymm2, %ymm0, %ymm0
	vpblendvb	%ymm5, %ymm3, %ymm1, %ymm1

	# Stage 5, distance two, all comparators ascending.
	vpermq	$0x4e, %ymm0, %ymm2
	vpermq	$0x4e, %ymm1, %ymm3
	vpcmpgtq	%ymm2, %ymm0, %ymm4
	vpcmpgtq	%ymm3, %ymm1, %ymm5
	vpxor	.Lrole_far_asc(%rip), %ymm4, %ymm4
	vpxor	.Lrole_far_asc(%rip), %ymm5, %ymm5
	vpblendvb	%ymm4, %ymm2, %ymm0, %ymm0
	vpblendvb	%ymm5, %ymm3, %ymm1, %ymm1

	# Stage 6, adjacent pairs, all comparators ascending.
	vpermq	$0xb1, %ymm0, %ymm2
	vpermq	$0xb1, %ymm1, %ymm3
	vpcmpgtq	%ymm2, %ymm0, %ymm4
	vpcmpgtq	%ymm3, %ymm1, %ymm5
	vpxor	.Lrole_near_asc(%rip), %ymm4, %ymm4
	vpxor	.Lrole_near_asc(%rip), %ymm5, %ymm5
	vpblendvb	%ymm4, %ymm2, %ymm0, %ymm0
	vpblendvb	%ymm5, %ymm3, %ymm1, %ymm1

	vmovdqu	%ymm0, (%rsi)
	vmovdqu	%ymm1, 32(%rsi)

	addq	$64, %rsi
	cmpq	%rdx, %rsi
	jne	.Lgroup

	vzeroupper
.Lreturn:
	ret
	.size	sort8, .-sort8

	.section	.rodata
	.p2align	5

# A zero lane selects the minimum; an all-ones lane selects the maximum.
# These role masks are XORed with masks representing "current > partner".
.Lrole_initial:
	.quad	0, -1, -1, 0
.Lrole_far_asc:
	.quad	0, 0, -1, -1
.Lrole_far_desc:
	.quad	-1, -1, 0, 0
.Lrole_near_asc:
	.quad	0, -1, 0, -1
.Lrole_near_desc:
	.quad	-1, 0, -1, 0
.Lall_ones:
	.quad	-1, -1, -1, -1

	.section	.note.GNU-stack,"",@progbits
