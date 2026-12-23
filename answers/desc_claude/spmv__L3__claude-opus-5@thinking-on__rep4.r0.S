/* CSR sparse matrix-vector multiply: y = A*x
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 * r8  = val,   r9  = x,     16(%rsp) = y (after pushing %rbx)
 *
 * Uses AVX2 qword-index gathers (vgatherqpd) to fetch x[col[j]] four at a
 * time; the inner loop is unrolled 8x with two independent accumulators.
 */

	.text
	.globl	spmv
	.type	spmv,@function
spmv:
	push	%rbx
	mov	16(%rsp), %r10		/* y */

	test	%rdi, %rdi
	jle	.Ldone

	xor	%r11, %r11		/* i = 0 */

	.p2align 4
.Lrow:
	mov	(%rdx,%r11,8), %rax	/* j     = rowptr[i]   */
	mov	8(%rdx,%r11,8), %rsi	/* jend  = rowptr[i+1] */

	vxorpd	%ymm0, %ymm0, %ymm0	/* acc0 = 0 */
	vxorpd	%ymm4, %ymm4, %ymm4	/* acc1 = 0 */

	mov	%rsi, %rbx
	sub	%rax, %rbx		/* remaining nonzeros */
	cmp	$8, %rbx
	jl	.Lv4

	.p2align 4
.L8:
	vmovdqu	(%rcx,%rax,8), %ymm1	/* col[j..j+3]   */
	vmovdqu	32(%rcx,%rax,8), %ymm5	/* col[j+4..j+7] */

	vpcmpeqd %ymm3, %ymm3, %ymm3	/* all-ones gather mask */
	vgatherqpd %ymm3, (%r9,%ymm1,8), %ymm2

	vpcmpeqd %ymm3, %ymm3, %ymm3
	vgatherqpd %ymm3, (%r9,%ymm5,8), %ymm6

	vmulpd	(%r8,%rax,8), %ymm2, %ymm2
	vmulpd	32(%r8,%rax,8), %ymm6, %ymm6

	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm6, %ymm4, %ymm4

	add	$8, %rax
	mov	%rsi, %rbx
	sub	%rax, %rbx
	cmp	$8, %rbx
	jge	.L8

.Lv4:
	vaddpd	%ymm4, %ymm0, %ymm0
	cmp	$4, %rbx
	jl	.Lhsum

	vmovdqu	(%rcx,%rax,8), %ymm1
	vpcmpeqd %ymm3, %ymm3, %ymm3
	vgatherqpd %ymm3, (%r9,%ymm1,8), %ymm2
	vmulpd	(%r8,%rax,8), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	add	$4, %rax

.Lhsum:
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	.p2align 4
.Ltail:
	cmp	%rsi, %rax
	jge	.Lstore
	mov	(%rcx,%rax,8), %rbx	/* c = col[j]          */
	vmovsd	(%r9,%rbx,8), %xmm1	/* x[c]                */
	vmulsd	(%r8,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	inc	%rax
	jmp	.Ltail

.Lstore:
	vmovsd	%xmm0, (%r10,%r11,8)	/* y[i] = sum */

	inc	%r11
	cmp	%rdi, %r11
	jl	.Lrow

.Ldone:
	vzeroupper
	pop	%rbx
	ret

	.size	spmv, .-spmv
	.section	.note.GNU-stack,"",@progbits
