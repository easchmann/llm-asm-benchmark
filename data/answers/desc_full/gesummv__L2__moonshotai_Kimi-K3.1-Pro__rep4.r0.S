	.text
	.p2align 4
	.globl	gesummv
	.type	gesummv, @function

gesummv:
	# Arguments:
	#   rdi  = n
	#   xmm0 = alpha
	#   xmm1 = beta
	#   rsi  = A
	#   rdx  = B
	#   rcx  = tmp (unused)
	#   r8   = x
	#   r9   = y
	#
	# rsi and rdx always point to the current rows of A and B.

	movq	%rdi, %r11
	andq	$-4, %r11		# r11 = largest multiple of 4 <= n
	xorl	%r10d, %r10d		# r10 = row index i

.Lrow_loop:
	xorl	%eax, %eax		# rax = column index j
	vxorpd	%ymm2, %ymm2, %ymm2	# vector accumulator for A*x
	vxorpd	%ymm3, %ymm3, %ymm3	# vector accumulator for B*x

.Lvector_loop:
	cmpq	%r11, %rax
	jge	.Lreduce

	# Load x once and use it for both matrix rows.
	vmovupd	(%r8,%rax,8), %ymm5

	vmovupd	(%rsi,%rax,8), %ymm4
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2

	vmovupd	(%rdx,%rax,8), %ymm6
	vmulpd	%ymm5, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm3, %ymm3

	addq	$4, %rax
	jmp	.Lvector_loop

.Lreduce:
	# Horizontally reduce the four lanes of the A accumulator.
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	# Horizontally reduce the four lanes of the B accumulator.
	vextractf128	$1, %ymm3, %xmm4
	vaddpd	%xmm4, %xmm3, %xmm3
	vunpckhpd	%xmm3, %xmm3, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3

.Lscalar_tail:
	cmpq	%rdi, %rax
	jge	.Lstore_y

	vmovsd	(%r8,%rax,8), %xmm4

	vmovsd	(%rsi,%rax,8), %xmm5
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2

	vmovsd	(%rdx,%rax,8), %xmm5
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3

	incq	%rax
	jmp	.Lscalar_tail

.Lstore_y:
	# y[i] = alpha * (A*x)[i] + beta * (B*x)[i]
	vmulsd	%xmm0, %xmm2, %xmm2
	vmulsd	%xmm1, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9,%r10,8)

	# Advance to the next matrix rows.
	leaq	(%rsi,%rdi,8), %rsi
	leaq	(%rdx,%rdi,8), %rdx

	incq	%r10
	cmpq	%rdi, %r10
	jl	.Lrow_loop

	vzeroupper
	ret

	.size	gesummv, .-gesummv
	.section	.note.GNU-stack,"",@progbits
