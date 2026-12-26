/* LU decomposition with partial pivoting (row-major), x86-64 AT&T syntax */
/* long lu(long n, double *A, long *ipiv)                                 */
/*   rdi = n, rsi = A, rdx = ipiv  -> rax = info                          */

	.text
	.globl	lu
	.type	lu, @function
lu:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r14		/* n            */
	movq	%rsi, %r15		/* A            */
	movq	%rdx, %r13		/* ipiv         */
	xorl	%r8d, %r8d		/* info = 0     */
	movq	%r14, %r9
	shlq	$3, %r9			/* stride bytes = n*8 */

	/* xmm7 = 0x7fffffffffffffff  (abs mask) */
	vpcmpeqd	%xmm7, %xmm7, %xmm7
	vpsrlq	$1, %xmm7, %xmm7

	xorl	%r10d, %r10d		/* k = 0 */

.Lkloop:
	cmpq	%r14, %r10
	jge	.Ldone

	/* r11 = &A[k][0] ; rbx = &A[k][k] */
	movq	%r10, %rax
	imulq	%r9, %rax
	leaq	(%r15,%rax), %r11
	leaq	(%r11,%r10,8), %rbx

/* ---------------- pivot search ---------------- */
	movq	%r10, %rcx		/* p = k */
	vmovsd	(%rbx), %xmm0
	vandpd	%xmm7, %xmm0, %xmm0	/* best = |A[k][k]| */
	movq	%r10, %rsi		/* i = k */
	movq	%rbx, %rax		/* &A[i][k] */
.Lpiv:
	incq	%rsi
	cmpq	%r14, %rsi
	jge	.Lpivdone
	addq	%r9, %rax
	vmovsd	(%rax), %xmm1
	vandpd	%xmm7, %xmm1, %xmm1
	vucomisd	%xmm0, %xmm1	/* |A[i][k]| vs best */
	jbe	.Lpiv			/* not strictly greater (or unordered) */
	vmovapd	%xmm1, %xmm0
	movq	%rsi, %rcx
	jmp	.Lpiv
.Lpivdone:
	movq	%rcx, (%r13,%r10,8)	/* ipiv[k] = p */

	/* rbp = &A[p][0] ; test A[p][k] != 0 */
	movq	%rcx, %rax
	imulq	%r9, %rax
	leaq	(%r15,%rax), %rbp
	vmovsd	(%rbp,%r10,8), %xmm2
	vxorpd	%xmm3, %xmm3, %xmm3
	vucomisd	%xmm3, %xmm2
	jp	.Lnonzero		/* NaN -> treat as nonzero */
	je	.Lzerocol

/* ---------------- nonzero pivot ---------------- */
.Lnonzero:
	cmpq	%r10, %rcx
	je	.Lnoswap

	/* swap rows k and p, all n columns */
	movq	%r11, %rdi		/* row k walker */
	movq	%rbp, %rdx		/* row p walker */
	movq	%r14, %rcx		/* count */
	cmpq	$4, %rcx
	jb	.Lswtail
.Lsw4:
	vmovupd	(%rdi), %ymm0
	vmovupd	(%rdx), %ymm1
	vmovupd	%ymm1, (%rdi)
	vmovupd	%ymm0, (%rdx)
	addq	$32, %rdi
	addq	$32, %rdx
	subq	$4, %rcx
	cmpq	$4, %rcx
	jae	.Lsw4
.Lswtail:
	testq	%rcx, %rcx
	jz	.Lnoswap
.Lsw1:
	vmovsd	(%rdi), %xmm0
	vmovsd	(%rdx), %xmm1
	vmovsd	%xmm1, (%rdi)
	vmovsd	%xmm0, (%rdx)
	addq	$8, %rdi
	addq	$8, %rdx
	decq	%rcx
	jnz	.Lsw1

.Lnoswap:
	/* scale column below diagonal: A[i][k] /= A[k][k] */
	vmovsd	(%rbx), %xmm4
	leaq	1(%r10), %rsi
	movq	%rbx, %rax
.Lscale:
	cmpq	%r14, %rsi
	jge	.Lupdate
	addq	%r9, %rax
	vmovsd	(%rax), %xmm0
	vdivsd	%xmm4, %xmm0, %xmm0
	vmovsd	%xmm0, (%rax)
	incq	%rsi
	jmp	.Lscale

.Lzerocol:
	testq	%r8, %r8
	jnz	.Lupdate
	leaq	1(%r10), %r8		/* info = k+1 */

/* ---------------- trailing submatrix update ---------------- */
.Lupdate:
	movq	%r14, %r12
	subq	%r10, %r12
	decq	%r12			/* m = n-1-k */
	jle	.Lknext

	leaq	8(%rbx), %rbp		/* &A[k][k+1] */
	movq	%rbx, %rax		/* &A[i][k], i starts at k */
	movq	%r12, %rsi		/* remaining rows */

.Lrow:
	addq	%r9, %rax		/* &A[i][k] */
	vbroadcastsd	(%rax), %ymm5	/* l = A[i][k] */
	leaq	8(%rax), %rdi		/* &A[i][k+1] */
	movq	%rbp, %rdx		/* &A[k][k+1] */
	movq	%r12, %rcx		/* j count */

	cmpq	$8, %rcx
	jb	.Lj4
.Lj8:
	vmovupd	(%rdx), %ymm0
	vmovupd	32(%rdx), %ymm1
	vmulpd	%ymm5, %ymm0, %ymm0
	vmulpd	%ymm5, %ymm1, %ymm1
	vmovupd	(%rdi), %ymm2
	vmovupd	32(%rdi), %ymm3
	vsubpd	%ymm0, %ymm2, %ymm2
	vsubpd	%ymm1, %ymm3, %ymm3
	vmovupd	%ymm2, (%rdi)
	vmovupd	%ymm3, 32(%rdi)
	addq	$64, %rdx
	addq	$64, %rdi
	subq	$8, %rcx
	cmpq	$8, %rcx
	jae	.Lj8
.Lj4:
	cmpq	$4, %rcx
	jb	.Ljtail
	vmovupd	(%rdx), %ymm0
	vmulpd	%ymm5, %ymm0, %ymm0
	vmovupd	(%rdi), %ymm2
	vsubpd	%ymm0, %ymm2, %ymm2
	vmovupd	%ymm2, (%rdi)
	addq	$32, %rdx
	addq	$32, %rdi
	subq	$4, %rcx
.Ljtail:
	testq	%rcx, %rcx
	jz	.Lrowdone
.Lj1:
	vmovsd	(%rdx), %xmm0
	vmulsd	%xmm5, %xmm0, %xmm0
	vmovsd	(%rdi), %xmm2
	vsubsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, (%rdi)
	addq	$8, %rdx
	addq	$8, %rdi
	decq	%rcx
	jnz	.Lj1
.Lrowdone:
	decq	%rsi
	jnz	.Lrow

.Lknext:
	incq	%r10
	jmp	.Lkloop

.Ldone:
	vzeroupper
	movq	%r8, %rax
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	lu, .-lu
	.section	.note.GNU-stack,"",@progbits
