	.text
	.globl	atax
	.type	atax, @function
atax:
	/* rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp */
	movq	%rsi, %r11
	andq	$-4, %r11		/* r11 = n rounded down to a multiple of 4 */

	/* clear y (its initial contents are undefined) */
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%r10d, %r10d		/* j = 0 */
.Lclear_vec:
	cmpq	%r11, %r10
	jge	.Lclear_scalar
	vmovupd	%ymm0, (%r8,%r10,8)
	addq	$4, %r10
	jmp	.Lclear_vec
.Lclear_scalar:
	cmpq	%rsi, %r10
	jge	.Lrow
	vmovsd	%xmm0, (%r8,%r10,8)
	addq	$1, %r10
	jmp	.Lclear_scalar

	/* row loop: rdi counts rows down from m (m >= 1, so entry is safe) */
.Lrow:
	/* s = dot(A[i][:], x) */
	vxorpd	%ymm0, %ymm0, %ymm0	/* four partial sums */
	xorl	%r10d, %r10d		/* j = 0 */
.Ldot_vec:
	cmpq	%r11, %r10
	jge	.Ldot_reduce
	vmovupd	(%rdx,%r10,8), %ymm1
	vmulpd	(%rcx,%r10,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r10
	jmp	.Ldot_vec
.Ldot_reduce:
	vextractf128	$1, %ymm0, %xmm1	/* fold 4 lanes into 1 */
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
.Ldot_scalar:
	cmpq	%rsi, %r10
	jge	.Ldot_done
	vmovsd	(%rdx,%r10,8), %xmm1
	vmulsd	(%rcx,%r10,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$1, %r10
	jmp	.Ldot_scalar
.Ldot_done:
	vmovsd	%xmm0, (%r9)		/* tmp[i] = s */

	/* y[j] += A[i][j] * s for all j */
	vbroadcastsd	(%r9), %ymm1	/* splat s to all 4 lanes */
	xorl	%r10d, %r10d		/* j = 0 */
.Lupd_vec:
	cmpq	%r11, %r10
	jge	.Lupd_scalar
	vmovupd	(%rdx,%r10,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	(%r8,%r10,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%r8,%r10,8)
	addq	$4, %r10
	jmp	.Lupd_vec
.Lupd_scalar:
	cmpq	%rsi, %r10
	jge	.Lnext_row
	vmovsd	(%rdx,%r10,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	(%r8,%r10,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r8,%r10,8)
	addq	$1, %r10
	jmp	.Lupd_scalar
.Lnext_row:
	leaq	(%rdx,%rsi,8), %rdx	/* advance A by one row (8*n bytes) */
	addq	$8, %r9			/* advance tmp pointer */
	subq	$1, %rdi
	jne	.Lrow

	vzeroupper
	ret
	.size	atax, .-atax
	.section	.note.GNU-stack,"",@progbits
