/* LU decomposition with partial pivoting
 * long lu(long n, double *A, long *ipiv)
 *   rdi = n, rsi = A, rdx = ipiv, returns info in rax
 *
 * x86-64 System V, GNU as, AT&T syntax.  SSE2/AVX only (no FMA, no AVX-512)
 * so that the arithmetic is bit-identical to the reference C code
 * (separate multiply and subtract roundings).
 */

	.section .rodata
	.align	32
.Labsmask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff

	.text
	.globl	lu
	.type	lu, @function
lu:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r8		/* r8  = n                */
	movq	%rdx, %r10		/* r10 = ipiv             */
	movq	%rsi, %rbp		/* rbp = &A[k][0], k = 0  */
	xorl	%eax, %eax		/* info = 0               */
	leaq	0(,%r8,8), %r11		/* r11 = stride = n*8     */
	xorl	%ecx, %ecx		/* rcx = k = 0            */

/* ------------------------------------------------------------------ */
.Lkloop:
	cmpq	%r8, %rcx
	jge	.Ldone
	leaq	(%rbp,%rcx,8), %r12	/* r12 = &A[k][k] */

/* ---------------- pivot search ------------------------------------ */
	movq	%rcx, %r13		/* p = k */
	vmovsd	(%r12), %xmm0
	vandpd	.Labsmask(%rip), %xmm0, %xmm0	/* best = |A[k][k]| */
	leaq	1(%rcx), %rdi		/* i = k+1 */
	movq	%r12, %r14		/* ptr = &A[k][k] */
	cmpq	%r8, %rdi
	jge	.Lpivdone
.Lpiv:
	addq	%r11, %r14		/* ptr = &A[i][k] */
	vmovsd	(%r14), %xmm1
	vandpd	.Labsmask(%rip), %xmm1, %xmm1
	vucomisd %xmm0, %xmm1		/* |A[i][k]| > best ? */
	jbe	.Lpivnext
	vmovapd	%xmm1, %xmm0
	movq	%rdi, %r13		/* p = i */
.Lpivnext:
	incq	%rdi
	cmpq	%r8, %rdi
	jl	.Lpiv
.Lpivdone:
	movq	%r13, (%r10,%rcx,8)	/* ipiv[k] = p */

/* ---------------- &A[p][k] and zero test -------------------------- */
	movq	%r13, %rdi
	subq	%rcx, %rdi		/* p - k */
	imulq	%r11, %rdi		/* (p-k)*stride */
	leaq	(%r12,%rdi,1), %r14	/* &A[p][k] */

	vxorpd	%xmm3, %xmm3, %xmm3
	vmovsd	(%r14), %xmm2
	vucomisd %xmm3, %xmm2
	jp	.Lnonzero		/* NaN  -> != 0.0 is true */
	jne	.Lnonzero

	/* pivot is exactly zero */
	testq	%rax, %rax
	jnz	.Lupdate
	leaq	1(%rcx), %rax		/* info = k+1 */
	jmp	.Lupdate

/* ---------------- row interchange --------------------------------- */
.Lnonzero:
	cmpq	%rcx, %r13
	je	.Lnoswap
	movq	%rbp, %rsi		/* &A[k][0] */
	leaq	(%rbp,%rdi,1), %rbx	/* &A[p][0] */
	movq	%r8, %rdx		/* j count = n */
.Lswap:
	vmovsd	(%rsi), %xmm0
	vmovsd	(%rbx), %xmm1
	vmovsd	%xmm1, (%rsi)
	vmovsd	%xmm0, (%rbx)
	addq	$8, %rsi
	addq	$8, %rbx
	decq	%rdx
	jnz	.Lswap

/* ---------------- scale column k ---------------------------------- */
.Lnoswap:
	vmovsd	(%r12), %xmm0		/* pivot = A[k][k] */
	leaq	1(%rcx), %rdi		/* i = k+1 */
	movq	%r12, %r14
	cmpq	%r8, %rdi
	jge	.Lupdate
.Lscale:
	addq	%r11, %r14		/* &A[i][k] */
	vmovsd	(%r14), %xmm1
	vdivsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r14)
	incq	%rdi
	cmpq	%r8, %rdi
	jl	.Lscale

/* ---------------- rank-1 update ----------------------------------- */
.Lupdate:
	movq	%r8, %rbx
	subq	%rcx, %rbx
	decq	%rbx			/* m = n-k-1 */
	jle	.Lnextk

	leaq	8(%r12), %rsi		/* &A[k][k+1] */
	movq	%r12, %r14		/* &A[i][k], start at i = k */
	movq	%rbx, %r13		/* i counter = m */

.Liloop:
	addq	%r11, %r14		/* &A[i][k] */
	vbroadcastsd (%r14), %ymm15	/* lik */
	leaq	8(%r14), %rdi		/* &A[i][k+1] */
	movq	%rsi, %rdx		/* &A[k][k+1] */
	movq	%rbx, %r15		/* j count = m */

	subq	$4, %r15
	jb	.Ltailsetup
.Lj4:
	vmovupd	(%rdx), %ymm0
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	(%rdi), %ymm1
	vsubpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rdi)
	addq	$32, %rdx
	addq	$32, %rdi
	subq	$4, %r15
	jae	.Lj4
.Ltailsetup:
	addq	$4, %r15
	jz	.Lidone
.Ljtail:
	vmovsd	(%rdx), %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	(%rdi), %xmm1
	vsubsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rdi)
	addq	$8, %rdx
	addq	$8, %rdi
	decq	%r15
	jnz	.Ljtail
.Lidone:
	decq	%r13
	jnz	.Liloop

/* ---------------- next k ------------------------------------------ */
.Lnextk:
	addq	%r11, %rbp		/* &A[k+1][0] */
	incq	%rcx
	jmp	.Lkloop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	lu, .-lu
	.section .note.GNU-stack,"",@progbits
