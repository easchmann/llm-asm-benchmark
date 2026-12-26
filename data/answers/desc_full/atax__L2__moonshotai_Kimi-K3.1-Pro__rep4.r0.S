	.text
	.globl	atax
	.type	atax, @function
atax:
	/* rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp */
	pushq	%r12
	pushq	%r13

	/* r12 = n rounded down to a multiple of four. */
	movq	%rsi, %r12
	andq	$-4, %r12

	/* r13 = row stride in bytes. */
	leaq	(,%rsi,8), %r13

	/* tmp[i] = dot(A[i,:], x). */
	movq	%rdx, %r11		/* current row of A */
	xorl	%r10d, %r10d		/* i */
.Lax_row:
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax		/* j */

.Lax_vector:
	cmpq	%r12, %rax
	jae	.Lax_reduce
	vmovupd	(%r11,%rax,8), %ymm1
	vmulpd	(%rcx,%rax,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %rax
	jmp	.Lax_vector

.Lax_reduce:
	/* Reduce the four vector accumulators to one scalar. */
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Lax_tail:
	cmpq	%rsi, %rax
	jae	.Lax_store
	vmovsd	(%r11,%rax,8), %xmm1
	vmulsd	(%rcx,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rax
	jmp	.Lax_tail

.Lax_store:
	vmovsd	%xmm0, (%r9,%r10,8)
	addq	%r13, %r11
	incq	%r10
	cmpq	%rdi, %r10
	jb	.Lax_row

	/* y is output-only, so initialize every element to zero. */
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax
.Ly_zero_vector:
	cmpq	%r12, %rax
	jae	.Ly_zero_tail
	vmovupd	%ymm0, (%r8,%rax,8)
	addq	$4, %rax
	jmp	.Ly_zero_vector

.Ly_zero_tail:
	cmpq	%rsi, %rax
	jae	.Latx_begin
	vmovsd	%xmm0, (%r8,%rax,8)
	incq	%rax
	jmp	.Ly_zero_tail

	/* Accumulate y += A[i,:] * tmp[i], one row at a time. */
.Latx_begin:
	movq	%rdx, %r11		/* current row of A */
	xorl	%r10d, %r10d		/* i */

.Latx_row:
	vbroadcastsd	(%r9,%r10,8), %ymm2
	xorl	%eax, %eax		/* j */

.Latx_vector:
	cmpq	%r12, %rax
	jae	.Latx_tail
	vmovupd	(%r11,%rax,8), %ymm0
	vmulpd	%ymm2, %ymm0, %ymm0
	vaddpd	(%r8,%rax,8), %ymm0, %ymm0
	vmovupd	%ymm0, (%r8,%rax,8)
	addq	$4, %rax
	jmp	.Latx_vector

.Latx_tail:
	cmpq	%rsi, %rax
	jae	.Latx_next_row
	vmovsd	(%r11,%rax,8), %xmm0
	vmulsd	%xmm2, %xmm0, %xmm0
	vaddsd	(%r8,%rax,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r8,%rax,8)
	incq	%rax
	jmp	.Latx_tail

.Latx_next_row:
	addq	%r13, %r11
	incq	%r10
	cmpq	%rdi, %r10
	jb	.Latx_row

	vzeroupper
	popq	%r13
	popq	%r12
	ret
	.size	atax, .-atax

	.section	.note.GNU-stack,"",@progbits
