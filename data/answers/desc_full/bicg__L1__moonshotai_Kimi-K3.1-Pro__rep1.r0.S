	.text
	.globl	bicg
	.type	bicg, @function
	.p2align	4
bicg:
	# The seventh argument, r, is on the stack.
	movq	8(%rsp), %r10

	# Zero s[0..m-1].
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax
	movq	%rdi, %r11
	andq	$-4, %r11

.Lzero_vectors:
	cmpq	%r11, %rax
	jae	.Lzero_tail
	vmovups	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lzero_vectors

.Lzero_tail:
	cmpq	%rdi, %rax
	jae	.Lzero_done
	vmovsd	%xmm0, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lzero_tail

.Lzero_done:
	testq	%rsi, %rsi
	je	.Ldone

	# rdx points to the current row of A, r8 to q[i], and r10 to r[i].
.Lrow:
	# Four independent accumulators for q[i].
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm4, %ymm4, %ymm4
	vbroadcastsd	(%r10), %ymm5

	xorl	%r11d, %r11d
	movq	%rdi, %rax
	andq	$-16, %rax

	# Process sixteen columns per iteration.
.Lloop16:
	cmpq	%rax, %r11
	jae	.Lloop16_done

	vmovups	0(%rdx,%r11,8), %ymm6
	vmulpd	0(%r9,%r11,8), %ymm6, %ymm7
	vaddpd	%ymm7, %ymm1, %ymm1
	vmulpd	%ymm5, %ymm6, %ymm6
	vaddpd	0(%rcx,%r11,8), %ymm6, %ymm6
	vmovups	%ymm6, 0(%rcx,%r11,8)

	vmovups	32(%rdx,%r11,8), %ymm6
	vmulpd	32(%r9,%r11,8), %ymm6, %ymm7
	vaddpd	%ymm7, %ymm2, %ymm2
	vmulpd	%ymm5, %ymm6, %ymm6
	vaddpd	32(%rcx,%r11,8), %ymm6, %ymm6
	vmovups	%ymm6, 32(%rcx,%r11,8)

	vmovups	64(%rdx,%r11,8), %ymm6
	vmulpd	64(%r9,%r11,8), %ymm6, %ymm7
	vaddpd	%ymm7, %ymm3, %ymm3
	vmulpd	%ymm5, %ymm6, %ymm6
	vaddpd	64(%rcx,%r11,8), %ymm6, %ymm6
	vmovups	%ymm6, 64(%rcx,%r11,8)

	vmovups	96(%rdx,%r11,8), %ymm6
	vmulpd	96(%r9,%r11,8), %ymm6, %ymm7
	vaddpd	%ymm7, %ymm4, %ymm4
	vmulpd	%ymm5, %ymm6, %ymm6
	vaddpd	96(%rcx,%r11,8), %ymm6, %ymm6
	vmovups	%ymm6, 96(%rcx,%r11,8)

	addq	$16, %r11
	jmp	.Lloop16

.Lloop16_done:
	movq	%rdi, %rax
	andq	$-4, %rax

	# Process four columns per iteration.
.Lloop4:
	cmpq	%rax, %r11
	jae	.Lloop4_done
	vmovups	(%rdx,%r11,8), %ymm6
	vmulpd	(%r9,%r11,8), %ymm6, %ymm7
	vaddpd	%ymm7, %ymm1, %ymm1
	vmulpd	%ymm5, %ymm6, %ymm6
	vaddpd	(%rcx,%r11,8), %ymm6, %ymm6
	vmovups	%ymm6, (%rcx,%r11,8)
	addq	$4, %r11
	jmp	.Lloop4

.Lloop4_done:
	# Reduce the vector accumulators to a scalar in xmm1.
	vaddpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1
	vextractf128	$1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vpermilpd	$1, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

	# Handle the remaining columns and finish the dot product.
.Lscalar_tail:
	cmpq	%rdi, %r11
	jae	.Lstore_q
	vmovsd	(%rdx,%r11,8), %xmm6
	vmulsd	(%r9,%r11,8), %xmm6, %xmm7
	vaddsd	%xmm7, %xmm1, %xmm1
	vmulsd	%xmm5, %xmm6, %xmm6
	vaddsd	(%rcx,%r11,8), %xmm6, %xmm6
	vmovsd	%xmm6, (%rcx,%r11,8)
	incq	%r11
	jmp	.Lscalar_tail

.Lstore_q:
	vmovsd	%xmm1, (%r8)

	leaq	(%rdx,%rdi,8), %rdx
	addq	$8, %r8
	addq	$8, %r10
	decq	%rsi
	jnz	.Lrow

.Ldone:
	vzeroupper
	ret
	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
