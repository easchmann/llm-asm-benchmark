	.text
	.p2align 4
	.globl	sort8
	.type	sort8, @function
sort8:
	# Each iteration sorts eight int64_t values with a bitonic network.
	# ymm0 and ymm1 initially contain elements 0..3 and 4..7.
	shrq	$3, %rdi

	# Masks marking lanes that must receive the maximum of a comparison.
	vmovdqa	.LC0(%rip), %ymm4	# lanes 1,2
	vmovdqa	.LC1(%rip), %ymm5	# lanes 2,3
	vmovdqa	.LC2(%rip), %ymm6	# lanes 0,1
	vmovdqa	.LC3(%rip), %ymm7	# lanes 1,3
	vmovdqa	.LC4(%rip), %ymm8	# lanes 0,2

	.p2align 4
.Lsort8_group:
	vmovdqu	(%rsi), %ymm0
	vmovdqu	32(%rsi), %ymm1

	# Stage 1: adjacent pairs, alternately ascending and descending.
	vpermq	$0xb1, %ymm0, %ymm2		# [1,0,3,2]
	vpcmpgtq	%ymm2, %ymm0, %ymm3
	vpxor	%ymm4, %ymm3, %ymm3
	vpblendvb	%ymm3, %ymm2, %ymm0, %ymm0

	vpermq	$0xb1, %ymm1, %ymm2
	vpcmpgtq	%ymm2, %ymm1, %ymm3
	vpxor	%ymm4, %ymm3, %ymm3
	vpblendvb	%ymm3, %ymm2, %ymm1, %ymm1

	# Stage 2: distance two; first four ascending, last four descending.
	vpermq	$0x4e, %ymm0, %ymm2		# [2,3,0,1]
	vpcmpgtq	%ymm2, %ymm0, %ymm3
	vpxor	%ymm5, %ymm3, %ymm3
	vpblendvb	%ymm3, %ymm2, %ymm0, %ymm0

	vpermq	$0x4e, %ymm1, %ymm2
	vpcmpgtq	%ymm2, %ymm1, %ymm3
	vpxor	%ymm6, %ymm3, %ymm3
	vpblendvb	%ymm3, %ymm2, %ymm1, %ymm1

	# Stage 3: adjacent pairs, completing the ascending/descending halves.
	vpermq	$0xb1, %ymm0, %ymm2
	vpcmpgtq	%ymm2, %ymm0, %ymm3
	vpxor	%ymm7, %ymm3, %ymm3
	vpblendvb	%ymm3, %ymm2, %ymm0, %ymm0

	vpermq	$0xb1, %ymm1, %ymm2
	vpcmpgtq	%ymm2, %ymm1, %ymm3
	vpxor	%ymm8, %ymm3, %ymm3
	vpblendvb	%ymm3, %ymm2, %ymm1, %ymm1

	# Stage 4: merge across the two registers.
	# ymm2 = min(old ymm0, ymm1), ymm1 = max(old ymm0, ymm1).
	vpcmpgtq	%ymm1, %ymm0, %ymm3
	vpblendvb	%ymm3, %ymm1, %ymm0, %ymm2
	vpblendvb	%ymm3, %ymm0, %ymm1, %ymm1

	# Stage 5: distance two, ascending in both registers.
	vpermq	$0x4e, %ymm2, %ymm0
	vpcmpgtq	%ymm0, %ymm2, %ymm3
	vpxor	%ymm5, %ymm3, %ymm3
	vpblendvb	%ymm3, %ymm0, %ymm2, %ymm2

	vpermq	$0x4e, %ymm1, %ymm0
	vpcmpgtq	%ymm0, %ymm1, %ymm3
	vpxor	%ymm5, %ymm3, %ymm3
	vpblendvb	%ymm3, %ymm0, %ymm1, %ymm1

	# Stage 6: adjacent pairs, ascending.
	vpermq	$0xb1, %ymm2, %ymm0
	vpcmpgtq	%ymm0, %ymm2, %ymm3
	vpxor	%ymm7, %ymm3, %ymm3
	vpblendvb	%ymm3, %ymm0, %ymm2, %ymm2

	vpermq	$0xb1, %ymm1, %ymm0
	vpcmpgtq	%ymm0, %ymm1, %ymm3
	vpxor	%ymm7, %ymm3, %ymm3
	vpblendvb	%ymm3, %ymm0, %ymm1, %ymm1

	vmovdqu	%ymm2, (%rsi)
	vmovdqu	%ymm1, 32(%rsi)

	addq	$64, %rsi
	decq	%rdi
	jne	.Lsort8_group

	vzeroupper
	ret
	.size	sort8, .-sort8

	.section	.rodata
	.balign	32
.LC0:
	.quad	0, -1, -1, 0
.LC1:
	.quad	0, 0, -1, -1
.LC2:
	.quad	-1, -1, 0, 0
.LC3:
	.quad	0, -1, 0, -1
.LC4:
	.quad	-1, 0, -1, 0

	.section	.note.GNU-stack,"",@progbits
