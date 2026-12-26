	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	pushq	%rbx

	/* rbx = m rounded down to a multiple of four. */
	movq	%rsi, %rbx
	andq	$-4, %rbx

	/* r9 = current C row, r8 = A row i, rdx = i. */
	movq	%rdx, %r9
	movq	%rcx, %r8
	xorl	%edx, %edx

.Lrow_loop:
	/* For each i, start with j = 0 and A row j = A row 0. */
	movq	%rcx, %r10
	xorl	%r11d, %r11d

.Lcolumn_loop:
	/* Accumulate the dot product of A rows i and j in four lanes. */
	vxorpd	%ymm2, %ymm2, %ymm2
	xorl	%eax, %eax

.Lvector_test:
	cmpq	%rbx, %rax
	jge	.Lreduce
	vmovupd	(%r8,%rax,8), %ymm3
	vmulpd	(%r10,%rax,8), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	addq	$4, %rax
	jmp	.Lvector_test

.Lreduce:
	/* xmm2[63:0] = sum of the four vector accumulator lanes. */
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

	/* Handle the remaining m % 4 elements. */
.Lscalar_test:
	cmpq	%rsi, %rax
	jge	.Lstore
	vmovsd	(%r8,%rax,8), %xmm3
	vmulsd	(%r10,%rax,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	incq	%rax
	jmp	.Lscalar_test

.Lstore:
	/* C[i][j] = beta * C[i][j] + alpha * dot_product. */
	vmulsd	(%r9,%r11,8), %xmm1, %xmm3
	vmulsd	%xmm2, %xmm0, %xmm2
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r9,%r11,8)

	/* Advance to the next A row j and continue while j <= i. */
	leaq	(%r10,%rsi,8), %r10
	incq	%r11
	cmpq	%rdx, %r11
	jle	.Lcolumn_loop

	/* Advance C and A by one row, then increment i. */
	leaq	(%r9,%rdi,8), %r9
	leaq	(%r8,%rsi,8), %r8
	incq	%rdx
	cmpq	%rdi, %rdx
	jl	.Lrow_loop

	popq	%rbx
	vzeroupper
	ret
	.size	syrk, .-syrk

	.section	.note.GNU-stack,"",@progbits
