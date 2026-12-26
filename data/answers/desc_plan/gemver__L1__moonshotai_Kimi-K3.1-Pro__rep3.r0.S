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

	/* Stack arguments after the six pushes. */
	movq	56(%rsp), %r12		/* w */
	movq	64(%rsp), %r13		/* x */
	movq	72(%rsp), %r14		/* y */
	movq	80(%rsp), %r15		/* z */

	movq	%rdi, %rbx
	shlq	$3, %rbx		/* row stride: 8*n bytes */
	movq	%rdi, %rbp
	andq	$-4, %rbp		/* n rounded down to a multiple of 4 */

	/*
	 * Phase 1:
	 * A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	 */
	movq	%rsi, %r10		/* current row of A */
	xorl	%eax, %eax		/* i = 0 */
.Lphase1_row:
	vbroadcastsd	(%rdx,%rax,8), %ymm2
	vbroadcastsd	(%r8,%rax,8), %ymm3
	xorl	%r11d, %r11d		/* j = 0 */

.Lphase1_vector_test:
	cmpq	%rbp, %r11
	jae	.Lphase1_scalar_test

	vmovupd	(%r10,%r11,8), %ymm4
	vmovupd	(%rcx,%r11,8), %ymm5
	vmulpd	%ymm2, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	(%r9,%r11,8), %ymm5
	vmulpd	%ymm3, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r10,%r11,8)

	addq	$4, %r11
	jmp	.Lphase1_vector_test

.Lphase1_scalar_test:
	cmpq	%rdi, %r11
	jae	.Lphase1_row_done

	vmovsd	(%r10,%r11,8), %xmm4
	vmovsd	(%rcx,%r11,8), %xmm5
	vmulsd	%xmm2, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	(%r9,%r11,8), %xmm5
	vmulsd	%xmm3, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r10,%r11,8)

	incq	%r11
	jmp	.Lphase1_scalar_test

.Lphase1_row_done:
	addq	%rbx, %r10
	incq	%rax
	cmpq	%rdi, %rax
	jb	.Lphase1_row

	/*
	 * Phase 2:
	 * x[i] += beta * sum_j(A[j][i]*y[j]), followed by x[i] += z[i].
	 * Four adjacent output columns are processed together where possible.
	 */
	vbroadcastsd	%xmm1, %ymm15
	xorl	%eax, %eax		/* i = 0 */
	testq	%rbp, %rbp
	jz	.Lphase2_scalar_test

.Lphase2_vector_block:
	vxorpd	%ymm2, %ymm2, %ymm2	/* four column sums */
	leaq	(%rsi,%rax,8), %r11	/* &A[0][i] */
	xorl	%r10d, %r10d		/* j = 0 */

.Lphase2_vector_rows:
	vmovupd	(%r11), %ymm3
	vbroadcastsd	(%r14,%r10,8), %ymm4
	vmulpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	addq	%rbx, %r11
	incq	%r10
	cmpq	%rdi, %r10
	jb	.Lphase2_vector_rows

	vmulpd	%ymm15, %ymm2, %ymm2
	vmovupd	(%r13,%rax,8), %ymm5
	vaddpd	%ymm2, %ymm5, %ymm5
	vmovupd	(%r15,%rax,8), %ymm6
	vaddpd	%ymm6, %ymm5, %ymm5
	vmovupd	%ymm5, (%r13,%rax,8)

	addq	$4, %rax
	cmpq	%rbp, %rax
	jb	.Lphase2_vector_block

.Lphase2_scalar_test:
	cmpq	%rdi, %rax
	jae	.Lphase4_init

	vxorpd	%xmm2, %xmm2, %xmm2	/* scalar column sum */
	leaq	(%rsi,%rax,8), %r11	/* &A[0][i] */
	xorl	%r10d, %r10d		/* j = 0 */

.Lphase2_scalar_rows:
	vmovsd	(%r11), %xmm3
	vmovsd	(%r14,%r10,8), %xmm4
	vmulsd	%xmm4, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	addq	%rbx, %r11
	incq	%r10
	cmpq	%rdi, %r10
	jb	.Lphase2_scalar_rows

	vmulsd	%xmm1, %xmm2, %xmm2
	vmovsd	(%r13,%rax,8), %xmm5
	vaddsd	%xmm2, %xmm5, %xmm5
	vmovsd	(%r15,%rax,8), %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vmovsd	%xmm5, (%r13,%rax,8)

	incq	%rax
	jmp	.Lphase2_scalar_test

	/*
	 * Phase 4:
	 * w[i] += alpha * sum_j(A[i][j]*x[j])
	 */
.Lphase4_init:
	movq	%rsi, %r10		/* current row of A */
	xorl	%eax, %eax		/* i = 0 */

.Lphase4_row:
	vxorpd	%ymm2, %ymm2, %ymm2	/* dot-product accumulator */
	xorl	%r11d, %r11d		/* j = 0 */

.Lphase4_vector_test:
	cmpq	%rbp, %r11
	jae	.Lphase4_reduce

	vmovupd	(%r10,%r11,8), %ymm3
	vmovupd	(%r13,%r11,8), %ymm4
	vmulpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2

	addq	$4, %r11
	jmp	.Lphase4_vector_test

.Lphase4_reduce:
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

.Lphase4_scalar_test:
	cmpq	%rdi, %r11
	jae	.Lphase4_finish_row

	vmovsd	(%r10,%r11,8), %xmm3
	vmovsd	(%r13,%r11,8), %xmm4
	vmulsd	%xmm4, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

	incq	%r11
	jmp	.Lphase4_scalar_test

.Lphase4_finish_row:
	vmulsd	%xmm0, %xmm2, %xmm2
	vmovsd	(%r12,%rax,8), %xmm5
	vaddsd	%xmm2, %xmm5, %xmm5
	vmovsd	%xmm5, (%r12,%rax,8)

	addq	%rbx, %r10
	incq	%rax
	cmpq	%rdi, %rax
	jb	.Lphase4_row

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
