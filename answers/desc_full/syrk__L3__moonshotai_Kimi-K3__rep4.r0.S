	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	/* System V ABI:
	 *   rdi = n, rsi = m, rdx = C, rcx = A
	 *   xmm0 = alpha, xmm1 = beta
	 * C(i,j) = alpha * (A row i . A row j) + beta * C(i,j), 0 <= j <= i < n
	 */
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14

	movq	%rsi, %r12
	andq	$-8, %r12		/* r12 = m rounded down to a multiple of 8 */

	movq	%rcx, %rbx		/* rbx = &A[i][0] */
	movq	%rdx, %r14		/* r14 = &C[i][0] */
	xorl	%r8d, %r8d		/* i = 0 */

.Li_loop:
	cmpq	%rdi, %r8
	jae	.Lreturn

	movq	%rcx, %r13		/* r13 = &A[j][0] */
	xorl	%r9d, %r9d		/* j = 0 */

.Lj_loop:
	/* dot = sum_{k=0}^{m-1} A[i][k] * A[j][k] */
	vxorpd	%ymm4, %ymm4, %ymm4	/* accumulator 0 */
	vxorpd	%ymm5, %ymm5, %ymm5	/* accumulator 1 */
	xorl	%r10d, %r10d		/* k = 0 */

	/* main vector loop: 8 doubles per iteration */
	testq	%r12, %r12
	je	.Lvec8_done
.Lvec8_loop:
	vmovupd	0(%rbx,%r10,8), %ymm2
	vmovupd	32(%rbx,%r10,8), %ymm3
	vmulpd	0(%r13,%r10,8), %ymm2, %ymm2
	vmulpd	32(%r13,%r10,8), %ymm3, %ymm3
	vaddpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm3, %ymm5, %ymm5
	addq	$8, %r10
	cmpq	%r12, %r10
	jb	.Lvec8_loop
.Lvec8_done:
	vaddpd	%ymm5, %ymm4, %ymm4

	/* optional extra block of 4 doubles */
	testl	$4, %esi
	je	.Lvec4_done
	vmovupd	0(%rbx,%r10,8), %ymm2
	vmulpd	0(%r13,%r10,8), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm4, %ymm4
	addq	$4, %r10
.Lvec4_done:

	/* horizontal sum of ymm4 into the low lane of xmm4 */
	vextractf128	$1, %ymm4, %xmm5
	vaddpd	%xmm5, %xmm4, %xmm4
	vshufpd	$1, %xmm4, %xmm4, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4

	/* scalar tail (m & 3 remaining elements) */
.Ltail_loop:
	cmpq	%rsi, %r10
	jae	.Ltail_done
	vmovsd	0(%rbx,%r10,8), %xmm2
	vmulsd	0(%r13,%r10,8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm4, %xmm4
	incq	%r10
	jmp	.Ltail_loop
.Ltail_done:

	/* C[i][j] = alpha*dot + beta*C[i][j] */
	vmulsd	%xmm0, %xmm4, %xmm4
	vmulsd	0(%r14,%r9,8), %xmm1, %xmm3
	vaddsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, 0(%r14,%r9,8)

	leaq	(%r13,%rsi,8), %r13	/* r13 = &A[j+1][0] */
	incq	%r9
	cmpq	%r8, %r9
	jbe	.Lj_loop		/* loop while j <= i (lower triangle) */

	leaq	(%rbx,%rsi,8), %rbx	/* rbx = &A[i+1][0] */
	leaq	(%r14,%rdi,8), %r14	/* r14 = &C[i+1][0] */
	incq	%r8
	jmp	.Li_loop

.Lreturn:
	vzeroupper
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	syrk, .-syrk
	.section	.note.GNU-stack,"",@progbits
