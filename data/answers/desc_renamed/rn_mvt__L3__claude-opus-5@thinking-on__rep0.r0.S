/* call-id: 473102 */
/*
 * void cross_accumulate(const double *b, double *v, long n,
 *                       const double *K, double *u, const double *c)
 *
 *   u[i] += sum_j K[j*n+i] * b[j]        (u += K * b)
 *   v[j] += sum_i K[j*n+i] * c[i]        (v += K^T * c)
 *
 * K is column-major, so column j is the contiguous block K + j*n.
 * We sweep over columns once: for each column j we do an AXPY of the
 * column into u (scale b[j]) and a dot product of the column with c
 * which is accumulated into v[j].
 *
 * Args: rdi=b, rsi=v, rdx=n, rcx=K, r8=u, r9=c
 */

	.text
	.globl	cross_accumulate
	.type	cross_accumulate, @function
cross_accumulate:
	push	%rbx
	push	%r12
	push	%r13

	test	%rdx, %rdx
	jle	.Ldone

	mov	%rdx, %r10		/* r10 = n*8 = column stride in bytes */
	shl	$3, %r10

	mov	%rdx, %rbx
	and	$-8, %rbx		/* rbx = n & ~7  (8-wide part)       */
	mov	%rdx, %r13
	and	$4, %r13		/* r13 = 4 if a 4-wide block remains */

	xor	%r11, %r11		/* j = 0 */

	.p2align 4
.Louter:
	vbroadcastsd (%rdi,%r11,8), %ymm0	/* ymm0 = b[j] in all lanes */
	vxorpd	%ymm1, %ymm1, %ymm1		/* dot accumulator 0 */
	vxorpd	%ymm7, %ymm7, %ymm7		/* dot accumulator 1 */

	mov	%rcx, %rax			/* rax = &K[j*n] */
	xor	%r12, %r12			/* i = 0 */

	test	%rbx, %rbx
	jz	.Lskip8

	.p2align 4
.Linner8:
	vmovupd	(%rax,%r12,8), %ymm2		/* K[i   .. i+3] */
	vmovupd	32(%rax,%r12,8), %ymm6		/* K[i+4 .. i+7] */

	vmovupd	(%r8,%r12,8), %ymm3		/* u[i   .. i+3] */
	vmovupd	32(%r8,%r12,8), %ymm8		/* u[i+4 .. i+7] */

	vmulpd	%ymm0, %ymm2, %ymm4
	vmulpd	%ymm0, %ymm6, %ymm9
	vaddpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm9, %ymm8, %ymm8

	vmovupd	%ymm3, (%r8,%r12,8)
	vmovupd	%ymm8, 32(%r8,%r12,8)

	vmovupd	(%r9,%r12,8), %ymm5		/* c[i   .. i+3] */
	vmovupd	32(%r9,%r12,8), %ymm10		/* c[i+4 .. i+7] */
	vmulpd	%ymm5, %ymm2, %ymm5
	vmulpd	%ymm10, %ymm6, %ymm10
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm10, %ymm7, %ymm7

	add	$8, %r12
	cmp	%rbx, %r12
	jb	.Linner8

.Lskip8:
	test	%r13, %r13
	jz	.Lskip4

	vmovupd	(%rax,%r12,8), %ymm2
	vmovupd	(%r8,%r12,8), %ymm3
	vmulpd	%ymm0, %ymm2, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%r12,8)
	vmovupd	(%r9,%r12,8), %ymm5
	vmulpd	%ymm5, %ymm2, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1

	add	$4, %r12

.Lskip4:
	/* horizontal reduction of ymm1 + ymm7 into xmm1 (low lane) */
	vaddpd	%ymm7, %ymm1, %ymm1
	vextractf128 $1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vhaddpd	%xmm1, %xmm1, %xmm1

	cmp	%rdx, %r12
	jae	.Lstorev

	.p2align 4
.Ltail:
	vmovsd	(%rax,%r12,8), %xmm2		/* K[j*n+i] */
	vmovsd	(%r8,%r12,8), %xmm3		/* u[i]     */
	vmulsd	%xmm0, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%r12,8)
	vmovsd	(%r9,%r12,8), %xmm5		/* c[i] */
	vmulsd	%xmm5, %xmm2, %xmm5
	vaddsd	%xmm5, %xmm1, %xmm1
	inc	%r12
	cmp	%rdx, %r12
	jb	.Ltail

.Lstorev:
	vaddsd	(%rsi,%r11,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi,%r11,8)

	add	%r10, %rcx			/* next column */
	inc	%r11
	cmp	%rdx, %r11
	jb	.Louter

	vzeroupper
.Ldone:
	pop	%r13
	pop	%r12
	pop	%rbx
	ret

	.size	cross_accumulate, .-cross_accumulate
	.section	.note.GNU-stack,"",@progbits
