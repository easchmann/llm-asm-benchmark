	.section .rodata
	.p2align 4
.Labs_mask:
	.quad	0x7fffffffffffffff, 0x7fffffffffffffff
.Lzero:
	.double	0.0
.Lone:
	.double	1.0
.Ltiny:
	.double	1.0e-99
.Lc085:
	.double	0.85
.Lc010:
	.double	0.10
.Lc075:
	.double	0.75
.Lc050:
	.double	0.50

	.text
	.globl	ni_flattening
	.type	ni_flattening, @function
ni_flattening:
	# rax points to q[7*i], and advances by one cell (56 bytes).
	movq	%rsi, %rax
	leaq	(%rdx,%rdi,8), %rcx		# end of flat
	movapd	.Labs_mask(%rip), %xmm8

	.p2align 4
.Lloop:
	# Test whether vx[i+1] < vx[i].  The unordered case also produces 1.
	movsd	120(%rax), %xmm0		# vx[i]
	comisd	176(%rax), %xmm0		# compare vx[i] with vx[i+1]
	jbe	.Loutput_one

	# d = abs(p[i+1] - p[i-1])
	movsd	200(%rax), %xmm0
	subsd	88(%rax), %xmm0
	andpd	%xmm8, %xmm0

	# denominator of b = max(abs(p[i+2] - p[i-2]), 1e-99)
	movsd	256(%rax), %xmm1
	subsd	32(%rax), %xmm1
	andpd	%xmm8, %xmm1
	maxsd	.Ltiny(%rip), %xmm1

	# xmm2 = b
	movsd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2

	# xmm4 = z = d / (gamma[i] * p[i])
	movsd	144(%rax), %xmm3
	mulsd	152(%rax), %xmm3
	movsd	%xmm0, %xmm4
	divsd	%xmm3, %xmm4

	# First candidate: clamp((0.85 - b) / 0.10, 0, 1).
	movsd	.Lc085(%rip), %xmm1
	subsd	%xmm2, %xmm1
	divsd	.Lc010(%rip), %xmm1
	maxsd	.Lzero(%rip), %xmm1
	minsd	.Lone(%rip), %xmm1

	# Second candidate: min((0.75 - z) / 0.50, 1).
	movsd	.Lc075(%rip), %xmm2
	subsd	%xmm4, %xmm2
	divsd	.Lc050(%rip), %xmm2
	minsd	.Lone(%rip), %xmm2

	# Take the larger candidate and apply the final cap.
	maxsd	%xmm2, %xmm1
	minsd	.Lone(%rip), %xmm1
	jmp	.Lstore

.Loutput_one:
	movsd	.Lone(%rip), %xmm1

.Lstore:
	movsd	%xmm1, (%rdx)
	addq	$56, %rax
	addq	$8, %rdx
	cmpq	%rcx, %rdx
	jne	.Lloop
	ret

	.size	ni_flattening, .-ni_flattening
	.section .note.GNU-stack,"",@progbits
