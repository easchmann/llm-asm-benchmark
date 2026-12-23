/* spmv: y = A*x for A in CSR format
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * System V AMD64:
 *   rdi = nrows
 *   rsi = ncols   (unused)
 *   rdx = rowptr
 *   rcx = col
 *   r8  = val
 *   r9  = x
 *   8(%rsp) = y   (16(%rsp) after pushing rbx)
 *
 * Uses AVX2 qword-indexed gathers (vgatherqpd) to fetch x[col[k]].
 * call-id: 650841
 */

	.text
	.globl	spmv
	.type	spmv,@function
	.align	16
spmv:
	pushq	%rbx
	movq	16(%rsp), %r10		/* r10 = y */

	testq	%rdi, %rdi
	jle	.Ldone

	xorl	%r11d, %r11d		/* r11 = i = 0 */

	.align	16
.Lrow:
	movq	(%rdx,%r11,8), %rax	/* k   = rowptr[i]   */
	movq	8(%rdx,%r11,8), %rbx	/* end = rowptr[i+1] */

	vxorpd	%xmm0, %xmm0, %xmm0	/* acc0 = 0 */
	vxorpd	%xmm5, %xmm5, %xmm5	/* acc1 = 0 */

	movq	%rbx, %rsi
	subq	%rax, %rsi		/* nnz in this row */
	cmpq	$8, %rsi
	jl	.Lcomb

	leaq	-7(%rbx), %rsi		/* limit for 8-wide blocks */

	.align	16
.Lv8:
	vmovdqu	(%rcx,%rax,8), %ymm1	/* 4 column indices */
	vmovdqu	32(%rcx,%rax,8), %ymm6	/* next 4 column indices */
	vpcmpeqd %ymm3, %ymm3, %ymm3	/* gather mask = all ones */
	vpcmpeqd %ymm7, %ymm7, %ymm7
	vxorpd	%xmm2, %xmm2, %xmm2
	vxorpd	%xmm4, %xmm4, %xmm4
	vgatherqpd %ymm3, (%r9,%ymm1,8), %ymm2	/* x[col[k..k+3]] */
	vgatherqpd %ymm7, (%r9,%ymm6,8), %ymm4	/* x[col[k+4..k+7]] */
	vmulpd	(%r8,%rax,8), %ymm2, %ymm2
	vmulpd	32(%r8,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm4, %ymm5, %ymm5
	addq	$8, %rax
	cmpq	%rsi, %rax
	jl	.Lv8

.Lcomb:
	vaddpd	%ymm5, %ymm0, %ymm0

	leaq	-3(%rbx), %rsi		/* limit for 4-wide blocks */
	cmpq	%rsi, %rax
	jge	.Lhsum

	.align	16
.Lv4:
	vmovdqu	(%rcx,%rax,8), %ymm1
	vpcmpeqd %ymm3, %ymm3, %ymm3
	vxorpd	%xmm2, %xmm2, %xmm2
	vgatherqpd %ymm3, (%r9,%ymm1,8), %ymm2
	vmulpd	(%r8,%rax,8), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$4, %rax
	cmpq	%rsi, %rax
	jl	.Lv4

.Lhsum:
	/* horizontal sum of ymm0 -> xmm0 (scalar) */
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	/* scalar tail: at most 3 elements */
	cmpq	%rbx, %rax
	jge	.Lstore

	.align	16
.Ltail:
	movq	(%rcx,%rax,8), %rsi	/* col[k] */
	vmovsd	(%r9,%rsi,8), %xmm1	/* x[col[k]] */
	vmulsd	(%r8,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$1, %rax
	cmpq	%rbx, %rax
	jl	.Ltail

.Lstore:
	vmovsd	%xmm0, (%r10,%r11,8)	/* y[i] = acc */

	addq	$1, %r11
	cmpq	%rdi, %r11
	jl	.Lrow

.Ldone:
	vzeroupper
	popq	%rbx
	ret
	.size	spmv, .-spmv
	.section	.note.GNU-stack,"",@progbits
