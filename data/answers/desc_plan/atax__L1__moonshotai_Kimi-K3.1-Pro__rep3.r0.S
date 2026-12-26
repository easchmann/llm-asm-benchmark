	.text
	.globl	atax
	.type	atax, @function
atax:
	/* r10 = current A row, r11 = row stride in bytes, rdx = n & ~3 */
	movq	%rdx, %r10
	movq	%rsi, %r11
	shlq	$3, %r11
	movq	%rsi, %rdx
	andq	$-4, %rdx

	/* Initialize every element of y to zero. */
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax
.Linit_vector:
	cmpq	%rdx, %rax
	jge	.Linit_tail
	vmovups	%ymm0, (%r8,%rax,8)
	addq	$4, %rax
	jmp	.Linit_vector

.Linit_tail:
	cmpq	%rsi, %rax
	jge	.Linit_done
	vmovsd	%xmm0, (%r8,%rax,8)
	incq	%rax
	jmp	.Linit_tail

.Linit_done:
	/* Process one matrix row per iteration. */
.Lrow_loop:
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax

	/* Accumulate four dot-product lanes at a time. */
.Ldot_vector:
	cmpq	%rdx, %rax
	jge	.Ldot_reduce
	vmovups	(%r10,%rax,8), %ymm2
	vmovups	(%rcx,%rax,8), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$4, %rax
	jmp	.Ldot_vector

	/* Reduce the four lanes to the low scalar lane of xmm0. */
.Ldot_reduce:
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	/* Complete the dot product with the scalar tail. */
.Ldot_tail:
	cmpq	%rsi, %rax
	jge	.Ldot_store
	vmovsd	(%r10,%rax,8), %xmm2
	vmulsd	(%rcx,%rax,8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	incq	%rax
	jmp	.Ldot_tail

.Ldot_store:
	vmovsd	%xmm0, (%r9)

	/* Broadcast tmp[i] for the y-update pass. */
	vbroadcastsd	(%r9), %ymm1
	xorl	%eax, %eax

.Lupdate_vector:
	cmpq	%rdx, %rax
	jge	.Lupdate_tail
	vmovups	(%r10,%rax,8), %ymm2
	vmovups	(%r8,%rax,8), %ymm3
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovups	%ymm3, (%r8,%rax,8)
	addq	$4, %rax
	jmp	.Lupdate_vector

.Lupdate_tail:
	cmpq	%rsi, %rax
	jge	.Lrow_done
	vmovsd	(%r10,%rax,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vmovsd	(%r8,%rax,8), %xmm3
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%rax,8)
	incq	%rax
	jmp	.Lupdate_tail

.Lrow_done:
	addq	%r11, %r10
	addq	$8, %r9
	decq	%rdi
	jnz	.Lrow_loop

	vzeroupper
	ret
	.size	atax, .-atax

	.section	.note.GNU-stack,"",@progbits
