/* call-id: 836837 */
/* y = M*x, M in CSR format
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 *   rdi = nrows
 *   rsi = ncols      (unused)
 *   rdx = rowptr
 *   rcx = col
 *   r8  = val
 *   r9  = x
 *   40(%rsp) = y     (after the 4 pushes below)
 */

	.text
	.globl	spmv
	.type	spmv, @function
spmv:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14

	movq	40(%rsp), %r10		/* y */

	testq	%rdi, %rdi
	jle	.Ldone

	xorq	%r11, %r11		/* i = 0 */

	.p2align 4
.Lrow:
	movq	(%rdx,%r11,8), %rax	/* j   = rowptr[i]   */
	movq	8(%rdx,%r11,8), %rbx	/* end = rowptr[i+1] */

	vxorpd	%xmm2, %xmm2, %xmm2	/* acc0 = 0 (clears full ymm2) */
	vxorpd	%xmm9, %xmm9, %xmm9	/* acc1 = 0                    */

	cmpq	%rbx, %rax
	jge	.Lhsum			/* empty row */

/* ---- 8 nonzeros per iteration ---- */
	movq	%rbx, %r13
	subq	$8, %r13		/* limit8 = end - 8 */
	cmpq	%r13, %rax
	jg	.Lv4

	.p2align 4
.Lvec8:
	vmovdqu	(%rcx,%rax,8), %ymm3		/* 4 column indices */
	vmovdqu	32(%rcx,%rax,8), %ymm7		/* 4 column indices */
	vpcmpeqd %ymm4, %ymm4, %ymm4		/* all-ones mask */
	vgatherqpd %ymm4, (%r9,%ymm3,8), %ymm5	/* x[col[j..j+3]] */
	vpcmpeqd %ymm4, %ymm4, %ymm4		/* mask is consumed */
	vgatherqpd %ymm4, (%r9,%ymm7,8), %ymm8	/* x[col[j+4..j+7]] */
	vmulpd	(%r8,%rax,8), %ymm5, %ymm5
	vmulpd	32(%r8,%rax,8), %ymm8, %ymm8
	vaddpd	%ymm5, %ymm2, %ymm2
	vaddpd	%ymm8, %ymm9, %ymm9
	addq	$8, %rax
	cmpq	%r13, %rax
	jle	.Lvec8

/* ---- at most one block of 4 remains ---- */
.Lv4:
	movq	%rbx, %r13
	subq	$4, %r13		/* limit4 = end - 4 */
	cmpq	%r13, %rax
	jg	.Lhsum

	vmovdqu	(%rcx,%rax,8), %ymm3
	vpcmpeqd %ymm4, %ymm4, %ymm4
	vgatherqpd %ymm4, (%r9,%ymm3,8), %ymm5
	vmulpd	(%r8,%rax,8), %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2
	addq	$4, %rax

/* ---- horizontal reduction of the two accumulators ---- */
.Lhsum:
	vaddpd	%ymm9, %ymm2, %ymm2
	vextractf128 $1, %ymm2, %xmm1
	vaddpd	%xmm1, %xmm2, %xmm2
	vunpckhpd %xmm2, %xmm2, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm0

/* ---- scalar remainder (0..3 elements, or whole short row) ---- */
	.p2align 4
.Lscal:
	cmpq	%rbx, %rax
	jge	.Lstore
	movq	(%rcx,%rax,8), %r14	/* c = col[j] */
	vmovsd	(%r9,%r14,8), %xmm1	/* x[c] */
	vmulsd	(%r8,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$1, %rax
	jmp	.Lscal

.Lstore:
	vmovsd	%xmm0, (%r10,%r11,8)	/* y[i] = sum */
	addq	$1, %r11
	cmpq	%rdi, %r11
	jl	.Lrow

.Ldone:
	vzeroupper
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	spmv, .-spmv
	.section	.note.GNU-stack,"",@progbits
