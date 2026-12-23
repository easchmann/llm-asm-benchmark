/* call-id: 738213 */
/* void combo_matvec(double *out, const double *Q, double b2, long n,
 *                   double *work, const double *P, double a1,
 *                   const double *xv)
 *
 * out[i] = a1 * sum_j P[j*n+i]*xv[j]  +  b2 * sum_j Q[j*n+i]*xv[j]
 *
 * Registers on entry:
 *   rdi = out, rsi = Q, xmm0 = b2, rdx = n, rcx = work,
 *   r8 = P, xmm1 = a1, r9 = xv
 *
 * Column-major matvec: accumulate column by column into out, so both
 * matrices are traversed in memory order.  `work` is not needed.
 */

	.text
	.globl	combo_matvec
	.type	combo_matvec, @function
combo_matvec:
	testq	%rdx, %rdx
	jle	.Lret_plain

	pushq	%rbx
	pushq	%r12
	pushq	%r13

	movq	%rdx, %r11
	andq	$-4, %r11		/* n4 = n & ~3  */
	movq	%rdx, %r12
	andq	$-8, %r12		/* n8 = n & ~7  */
	movq	%rdx, %r13
	shlq	$3, %r13		/* column stride in bytes = n*8 */

/* ---- out[] = 0 ------------------------------------------------------ */
	vxorpd	%xmm2, %xmm2, %xmm2	/* also zeroes upper half of ymm2 */
	xorl	%eax, %eax
	cmpq	%r11, %rax
	jge	.Lzero_tail
.Lzero_vec:
	vmovupd	%ymm2, (%rdi,%rax,8)
	addq	$4, %rax
	cmpq	%r11, %rax
	jl	.Lzero_vec
.Lzero_tail:
	cmpq	%rdx, %rax
	jge	.Lcol_start
.Lzero_sc:
	vmovsd	%xmm2, (%rdi,%rax,8)
	incq	%rax
	cmpq	%rdx, %rax
	jl	.Lzero_sc

/* ---- loop over columns --------------------------------------------- */
.Lcol_start:
	xorl	%ebx, %ebx		/* j = 0 */
.Lcol_loop:
	vmovsd	(%r9,%rbx,8), %xmm5	/* xv[j]            */
	vmulsd	%xmm1, %xmm5, %xmm6	/* ap = a1 * xv[j]  */
	vmulsd	%xmm0, %xmm5, %xmm7	/* bq = b2 * xv[j]  */
	vbroadcastsd %xmm6, %ymm3
	vbroadcastsd %xmm7, %ymm4

	xorl	%eax, %eax		/* i = 0 */
	cmpq	%r12, %rax
	jge	.Linner4_chk

/* 8 doubles per iteration */
.Linner8:
	vmovupd	(%r8,%rax,8), %ymm8
	vmovupd	32(%r8,%rax,8), %ymm10
	vmulpd	%ymm3, %ymm8, %ymm8
	vmulpd	%ymm3, %ymm10, %ymm10
	vmovupd	(%rsi,%rax,8), %ymm9
	vmovupd	32(%rsi,%rax,8), %ymm11
	vmulpd	%ymm4, %ymm9, %ymm9
	vmulpd	%ymm4, %ymm11, %ymm11
	vaddpd	%ymm9, %ymm8, %ymm8
	vaddpd	%ymm11, %ymm10, %ymm10
	vaddpd	(%rdi,%rax,8), %ymm8, %ymm8
	vaddpd	32(%rdi,%rax,8), %ymm10, %ymm10
	vmovupd	%ymm8, (%rdi,%rax,8)
	vmovupd	%ymm10, 32(%rdi,%rax,8)
	addq	$8, %rax
	cmpq	%r12, %rax
	jl	.Linner8

.Linner4_chk:
	cmpq	%r11, %rax
	jge	.Linner1_chk
/* 4 doubles per iteration */
.Linner4:
	vmovupd	(%r8,%rax,8), %ymm8
	vmulpd	%ymm3, %ymm8, %ymm8
	vmovupd	(%rsi,%rax,8), %ymm9
	vmulpd	%ymm4, %ymm9, %ymm9
	vaddpd	%ymm9, %ymm8, %ymm8
	vaddpd	(%rdi,%rax,8), %ymm8, %ymm8
	vmovupd	%ymm8, (%rdi,%rax,8)
	addq	$4, %rax
	cmpq	%r11, %rax
	jl	.Linner4

.Linner1_chk:
	cmpq	%rdx, %rax
	jge	.Lcol_next
/* scalar remainder */
.Linner1:
	vmovsd	(%r8,%rax,8), %xmm8
	vmulsd	%xmm6, %xmm8, %xmm8
	vmovsd	(%rsi,%rax,8), %xmm9
	vmulsd	%xmm7, %xmm9, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8
	vaddsd	(%rdi,%rax,8), %xmm8, %xmm8
	vmovsd	%xmm8, (%rdi,%rax,8)
	incq	%rax
	cmpq	%rdx, %rax
	jl	.Linner1

.Lcol_next:
	addq	%r13, %r8		/* P += n   (next column) */
	addq	%r13, %rsi		/* Q += n   (next column) */
	incq	%rbx
	cmpq	%rdx, %rbx
	jl	.Lcol_loop

	vzeroupper
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

.Lret_plain:
	ret
	.size	combo_matvec, .-combo_matvec
	.section	.note.GNU-stack,"",@progbits
