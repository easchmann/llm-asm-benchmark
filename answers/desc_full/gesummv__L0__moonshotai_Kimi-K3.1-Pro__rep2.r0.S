	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	# rdi = n, xmm0 = alpha, xmm1 = beta
	# rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

	movq	%rdi, %r10
	salq	$3, %r10              # r10 = row size in bytes

.Lrow:
	# Accumulators for two eight-element blocks.
	vxorpd	%ymm2, %ymm2, %ymm2   # A, elements 0..3
	vxorpd	%ymm3, %ymm3, %ymm3   # B, elements 0..3
	vxorpd	%ymm6, %ymm6, %ymm6   # A, elements 4..7
	vxorpd	%ymm7, %ymm7, %ymm7   # B, elements 4..7

	movq	%r10, %r11
	andq	$-64, %r11            # byte offset rounded down to 8 doubles
	xorl	%eax, %eax            # rax = current byte offset within row

	.p2align 4
.Lloop8:
	cmpq	%r11, %rax
	jae	.Lafter8

	vmovupd	(%r8,%rax), %ymm5
	vmovupd	(%rsi,%rax), %ymm4
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	vmovupd	(%rdx,%rax), %ymm4
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3

	vmovupd	32(%r8,%rax), %ymm5
	vmovupd	32(%rsi,%rax), %ymm4
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm6, %ymm6
	vmovupd	32(%rdx,%rax), %ymm4
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm7, %ymm7

	addq	$64, %rax
	jmp	.Lloop8

.Lafter8:
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3

	# Process one final group of four doubles, if present.
	leaq	32(%rax), %r11
	cmpq	%r10, %r11
	ja	.Lreduce

	vmovupd	(%r8,%rax), %ymm5
	vmovupd	(%rsi,%rax), %ymm4
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	vmovupd	(%rdx,%rax), %ymm4
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	addq	$32, %rax

.Lreduce:
	# Horizontally reduce the A and B accumulators.
	vextractf128 $1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2

	vextractf128 $1, %ymm3, %xmm4
	vaddpd	%xmm4, %xmm3, %xmm3
	vhaddpd	%xmm3, %xmm3, %xmm3

	# At most three scalar elements remain.
	.p2align 4
.Ltail:
	cmpq	%r10, %rax
	jae	.Lfinish_row

	vmovsd	(%rsi,%rax), %xmm4
	vmulsd	(%r8,%rax), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	vmovsd	(%rdx,%rax), %xmm4
	vmulsd	(%r8,%rax), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3

	addq	$8, %rax
	jmp	.Ltail

.Lfinish_row:
	vmovsd	%xmm2, (%rcx)         # tmp[i] = dot(A[i], x)
	vmulsd	%xmm0, %xmm2, %xmm2   # alpha * tmp[i]
	vmulsd	%xmm1, %xmm3, %xmm3   # beta * dot(B[i], x)
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9)

	addq	%r10, %rsi
	addq	%r10, %rdx
	addq	$8, %rcx
	addq	$8, %r9

	decq	%rdi
	jne	.Lrow

	vzeroupper
	ret
	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
