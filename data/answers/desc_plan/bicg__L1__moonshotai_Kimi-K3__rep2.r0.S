/* bicg: void bicg(long m, long n, const double *A, double *s,
 *                  double *q, const double *p, const double *r)
 *
 * System V AMD64:
 *   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r
 *
 * A is n x m row-major (A[i*m+j]). q[i] = sum_j A[i][j]*p[j];
 * s[j] += r[i]*A[i][j], with s zeroed first. AVX, no calls, no AVX-512.
 */

	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	movq	8(%rsp), %r10		/* r10 = r (7th arg, before pushes) */
	pushq	%rbx
	pushq	%r12
	pushq	%r13

	leaq	(,%rdi,8), %r13		/* r13 = m * 8 (row byte stride) */
	movq	%rdi, %rax
	andq	$-4, %rax
	leaq	(,%rax,8), %r12		/* r12 = (m & -4) * 8 (vector bound) */
	movq	%rdx, %rbx		/* rbx = &A[0][0], current row ptr */

	/* ---- Phase A: s[0..m-1] = 0 ---- */
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax
.Lzero_vec:
	cmpq	%r12, %rax
	jae	.Lzero_scalar
	vmovupd	%ymm0, (%rcx,%rax)
	addq	$32, %rax
	jmp	.Lzero_vec
.Lzero_scalar:
	cmpq	%r13, %rax
	jae	.Lzero_done
	vmovsd	%xmm0, (%rcx,%rax)
	addq	$8, %rax
	jmp	.Lzero_scalar
.Lzero_done:

	/* ---- Phase B: for i = 0 .. n-1 ---- */
	xorl	%r11d, %r11d		/* r11 = i */
.Lrow_loop:
	/* q[i] = sum_j A[i][j] * p[j] */
	vxorpd	%ymm0, %ymm0, %ymm0	/* accumulator */
	xorl	%eax, %eax		/* rax = j*8 */
.Ldot_vec:
	cmpq	%r12, %rax
	jae	.Ldot_reduce
	vmovupd	(%rbx,%rax), %ymm1
	vmulpd	(%r9,%rax), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$32, %rax
	jmp	.Ldot_vec
.Ldot_reduce:
	vextractf128	$1, %ymm0, %xmm1	/* horizontal sum to xmm0 low */
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
.Ldot_scalar:				/* tail: m mod 4 elements */
	cmpq	%r13, %rax
	jae	.Ldot_store
	vmovsd	(%rbx,%rax), %xmm1
	vmulsd	(%r9,%rax), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %rax
	jmp	.Ldot_scalar
.Ldot_store:
	vmovsd	%xmm0, (%r8,%r11,8)	/* q[i] = result */

	/* s[j] += r[i] * A[i][j] for all j */
	vbroadcastsd	(%r10,%r11,8), %ymm2	/* ymm2 = r[i] in all lanes */
	xorl	%eax, %eax
.Lupd_vec:
	cmpq	%r12, %rax
	jae	.Lupd_scalar
	vmovupd	(%rcx,%rax), %ymm1
	vmovupd	(%rbx,%rax), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1
	vmovupd	%ymm1, (%rcx,%rax)
	addq	$32, %rax
	jmp	.Lupd_vec
.Lupd_scalar:				/* tail: m mod 4 elements */
	cmpq	%r13, %rax
	jae	.Lupd_done
	vmovsd	(%rcx,%rax), %xmm1
	vmovsd	(%rbx,%rax), %xmm3
	vmulsd	%xmm3, %xmm2, %xmm3	/* xmm2 low lane = r[i] */
	vaddsd	%xmm3, %xmm1, %xmm1
	vmovsd	%xmm1, (%rcx,%rax)
	addq	$8, %rax
	jmp	.Lupd_scalar
.Lupd_done:

	addq	%r13, %rbx		/* next row of A */
	incq	%r11
	cmpq	%rsi, %r11
	jb	.Lrow_loop

	vzeroupper
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
