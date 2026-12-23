/* atax: y = A^T (A x), with tmp = A x
 *
 * Arguments (System V AMD64):
 *   rdi = m          rdi: row pointer of A (advances 8*n per row)
 *   rsi = n          rdi: remaining row count
 *   rdx = A          rsi: column index j
 *   rcx = x          r11: n & -4 (end of 4-wide vector part)
 *   r8  = y
 *   r9  = tmp
 *
 * Only caller-saved registers are used; no stack frame.
 */
	.text
	.globl	atax
	.type	atax, @function
atax:
	movq	%rsi, %r11
	andq	$-4, %r11		/* r11 = n rounded down to a multiple of 4 */

	/* ---- y[0..n-1] = 0.0 (initial contents undefined) ---- */
	xorl	%r10d, %r10d		/* j = 0 */
	vxorpd	%ymm2, %ymm2, %ymm2
.Lclear_vec:
	cmpq	%r11, %r10
	jge	.Lclear_scalar
	vmovupd	%ymm2, (%r8,%r10,8)
	addq	$4, %r10
	jmp	.Lclear_vec
.Lclear_scalar:
	cmpq	%rsi, %r10
	jge	.Lrow_loop
	vmovsd	%xmm2, (%r8,%r10,8)
	addq	$1, %r10
	jmp	.Lclear_scalar

	/* ---- outer loop over rows i (rdi counts down from m) ---- */
.Lrow_loop:
	testq	%rdi, %rdi
	jle	.Ldone

	/* s = dot(A[i][:], x) : 4-lane partial sums, then tail */
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%r10d, %r10d		/* j = 0 */
.Ldot_vec:
	cmpq	%r11, %r10
	jge	.Ldot_hsum
	vmovupd	(%rdx,%r10,8), %ymm1
	vmulpd	(%rcx,%r10,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r10
	jmp	.Ldot_vec
.Ldot_hsum:
	/* fold 4 lanes into lane 0 */
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	/* [p0+p2, p1+p3] */
	vhaddpd	%xmm0, %xmm0, %xmm0	/* lane 0 = total so far */
.Ldot_scalar:
	cmpq	%rsi, %r10
	jge	.Ldot_store
	vmovsd	(%rdx,%r10,8), %xmm1
	vmulsd	(%rcx,%r10,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$1, %r10
	jmp	.Ldot_scalar
.Ldot_store:
	vmovsd	%xmm0, (%r9)		/* tmp[i] = s */

	/* y[j] += A[i][j] * s for all j */
	vbroadcastsd (%r9), %ymm3
	xorl	%r10d, %r10d		/* j = 0 */
.Lupd_vec:
	cmpq	%r11, %r10
	jge	.Lupd_scalar
	vmovupd	(%rdx,%r10,8), %ymm4
	vmulpd	%ymm3, %ymm4, %ymm4
	vaddpd	(%r8,%r10,8), %ymm4, %ymm4
	vmovupd	%ymm4, (%r8,%r10,8)
	addq	$4, %r10
	jmp	.Lupd_vec
.Lupd_scalar:
	cmpq	%rsi, %r10
	jge	.Lrow_next
	vmovsd	(%rdx,%r10,8), %xmm4	/* xmm3 lane 0 still holds s */
	vmulsd	%xmm3, %xmm4, %xmm4
	vaddsd	(%r8,%r10,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%r8,%r10,8)
	addq	$1, %r10
	jmp	.Lupd_scalar

.Lrow_next:
	leaq	(%rdx,%rsi,8), %rdx	/* next row of A */
	addq	$8, %r9			/* next tmp[i] */
	subq	$1, %rdi
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	ret
	.size	atax, .-atax
	.section	.note.GNU-stack,"",@progbits
