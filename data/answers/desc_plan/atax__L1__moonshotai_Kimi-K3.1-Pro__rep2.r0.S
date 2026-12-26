	.text
	.globl	atax
	.type	atax, @function
atax:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Preserve arguments in callee-saved registers. */
	movq	%rdi, %r12		/* m */
	movq	%rsi, %r13		/* n */
	movq	%rdx, %r14		/* current A row */
	movq	%rcx, %r15		/* x */
	movq	%r8,  %rbx		/* y */
	movq	%r9,  %rbp		/* tmp */

	movq	%rsi, %rdi
	shlq	$3, %rdi		/* row_bytes = 8*n */
	movq	%rsi, %r11
	andq	$-4, %r11		/* n4 = n rounded down to a multiple of 4 */

	/* Zero y. */
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax
.Lzero_vector:
	cmpq	%r11, %rax
	jge	.Lzero_tail
	vmovupd	%ymm0, (%rbx,%rax,8)
	addq	$4, %rax
	jmp	.Lzero_vector

.Lzero_tail:
	cmpq	%r13, %rax
	jge	.Lrows_begin
	vmovsd	%xmm0, (%rbx,%rax,8)
	incq	%rax
	jmp	.Lzero_tail

.Lrows_begin:
	xorl	%esi, %esi		/* i = 0 */

.Lrow_loop:
	cmpq	%r12, %rsi
	jge	.Ldone

	/* Compute tmp[i] = dot(A[i], x). */
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax

.Ldot_vector:
	cmpq	%r11, %rax
	jge	.Ldot_reduce
	vmovupd	(%r14,%rax,8), %ymm1
	vmovupd	(%r15,%rax,8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %rax
	jmp	.Ldot_vector

.Ldot_reduce:
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vpermilpd $1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Ldot_tail:
	cmpq	%r13, %rax
	jge	.Ldot_done
	vmovsd	(%r14,%rax,8), %xmm1
	vmulsd	(%r15,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rax
	jmp	.Ldot_tail

.Ldot_done:
	vmovsd	%xmm0, (%rbp,%rsi,8)
	vbroadcastsd (%rbp,%rsi,8), %ymm3

	/* y[j] += A[i][j] * tmp[i] for every column j. */
	xorl	%eax, %eax

.Lupdate_vector:
	cmpq	%r11, %rax
	jge	.Lupdate_tail
	vmovupd	(%r14,%rax,8), %ymm1
	vmovupd	(%rbx,%rax,8), %ymm2
	vmulpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rbx,%rax,8)
	addq	$4, %rax
	jmp	.Lupdate_vector

.Lupdate_tail:
	cmpq	%r13, %rax
	jge	.Lrow_done
	vmovsd	(%r14,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%rbx,%rax,8), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rbx,%rax,8)
	incq	%rax
	jmp	.Lupdate_tail

.Lrow_done:
	addq	%rdi, %r14
	incq	%rsi
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	atax, .-atax

	.section	.note.GNU-stack,"",@progbits
