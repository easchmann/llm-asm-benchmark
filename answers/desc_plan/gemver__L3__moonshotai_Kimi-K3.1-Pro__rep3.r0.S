	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Persistent arguments and loop constants. */
	movq	%rdi, %r12		/* n */
	movq	%rsi, %rbx		/* original A base */
	movq	56(%rsp), %r13		/* w */
	movq	64(%rsp), %r14		/* x */
	movq	72(%rsp), %r15		/* y */
	movq	80(%rsp), %rbp		/* z */

	movq	%r12, %r10
	shlq	$3, %r10		/* row stride: 8*n */
	movq	%r12, %r11
	andq	$-4, %r11		/* n4 = n & ~3 */

	vmovapd	%xmm0, %xmm8		/* alpha */
	vmovapd	%xmm1, %xmm9		/* beta */

	/*
	 * Phase 1:
	 * A[i,j] += u1[i]*v1[j] + u2[i]*v2[j].
	 * RSI still contains the original A base.
	 */
	xorl	%edi, %edi		/* i = 0 */
.Lphase1_row:
	vbroadcastsd	(%rdx,%rdi,8), %ymm0	/* u1[i] */
	vbroadcastsd	(%r8,%rdi,8), %ymm1	/* u2[i] */
	xorl	%eax, %eax		/* j = 0 */

.Lphase1_vector:
	cmpq	%r11, %rax
	jge	.Lphase1_tail

	vmovupd	(%rsi,%rax,8), %ymm2
	vmovupd	(%rcx,%rax,8), %ymm3
	vmulpd	%ymm0, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2

	vmovupd	(%r9,%rax,8), %ymm3
	vmulpd	%ymm1, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2

	vmovupd	%ymm2, (%rsi,%rax,8)
	addq	$4, %rax
	jmp	.Lphase1_vector

.Lphase1_tail:
	cmpq	%r12, %rax
	jge	.Lphase1_row_done

	vmovsd	(%rsi,%rax,8), %xmm2
	vmulsd	(%rcx,%rax,8), %xmm0, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmulsd	(%r9,%rax,8), %xmm1, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%rsi,%rax,8)

	incq	%rax
	jmp	.Lphase1_tail

.Lphase1_row_done:
	addq	%r10, %rsi
	incq	%rdi
	cmpq	%r12, %rdi
	jl	.Lphase1_row

	/*
	 * Phase 2:
	 * x[j] += beta*y[i]*A[i,j], accumulating one row at a time.
	 */
	movq	%rbx, %rsi
	vbroadcastsd	%xmm9, %ymm9
	xorl	%edi, %edi

.Lphase2_row:
	vmovsd	(%r15,%rdi,8), %xmm0
	vmulsd	%xmm9, %xmm0, %xmm0	/* beta*y[i] */
	vbroadcastsd	%xmm0, %ymm0
	xorl	%eax, %eax

.Lphase2_vector:
	cmpq	%r11, %rax
	jge	.Lphase2_tail

	vmovupd	(%rsi,%rax,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%r14,%rax,8), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r14,%rax,8)

	addq	$4, %rax
	jmp	.Lphase2_vector

.Lphase2_tail:
	cmpq	%r12, %rax
	jge	.Lphase2_row_done

	vmovsd	(%rsi,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%r14,%rax,8), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%r14,%rax,8)

	incq	%rax
	jmp	.Lphase2_tail

.Lphase2_row_done:
	addq	%r10, %rsi
	incq	%rdi
	cmpq	%r12, %rdi
	jl	.Lphase2_row

	/* Add z to x exactly once. */
	xorl	%eax, %eax

.Ladd_z_vector:
	cmpq	%r11, %rax
	jge	.Ladd_z_tail

	vmovupd	(%r14,%rax,8), %ymm0
	vmovupd	(%rbp,%rax,8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r14,%rax,8)

	addq	$4, %rax
	jmp	.Ladd_z_vector

.Ladd_z_tail:
	cmpq	%r12, %rax
	jge	.Lphase3_setup

	vmovsd	(%r14,%rax,8), %xmm0
	vaddsd	(%rbp,%rax,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r14,%rax,8)

	incq	%rax
	jmp	.Ladd_z_tail

	/*
	 * Phase 3:
	 * w[i] += alpha * dot(A[i,0..n-1], x[0..n-1]).
	 */
.Lphase3_setup:
	movq	%rbx, %rsi
	xorl	%edi, %edi

.Lphase3_row:
	vxorpd	%ymm0, %ymm0, %ymm0	/* four-lane accumulator */
	xorl	%eax, %eax

.Lphase3_vector:
	cmpq	%r11, %rax
	jge	.Lphase3_reduce

	vmovupd	(%rsi,%rax,8), %ymm1
	vmovupd	(%r14,%rax,8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	addq	$4, %rax
	jmp	.Lphase3_vector

.Lphase3_reduce:
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Lphase3_tail:
	cmpq	%r12, %rax
	jge	.Lphase3_row_done

	vmovsd	(%rsi,%rax,8), %xmm1
	vmulsd	(%r14,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	incq	%rax
	jmp	.Lphase3_tail

.Lphase3_row_done:
	vmulsd	%xmm8, %xmm0, %xmm0
	vmovsd	(%r13,%rdi,8), %xmm1
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r13,%rdi,8)

	addq	%r10, %rsi
	incq	%rdi
	cmpq	%r12, %rdi
	jl	.Lphase3_row

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	gemver, .-gemver

	.section	.note.GNU-stack,"",@progbits
