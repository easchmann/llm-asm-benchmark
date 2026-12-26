/* call-id: 789329 */
/* LU decomposition with partial pivoting, row-major, unblocked (right-looking) */

	.section .rodata
	.align 16
.LCabs:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff

	.text
	.globl	lu
	.type	lu, @function

/*  long lu(long n, double *A, long *ipiv)
 *   rdi = n, rsi = A, rdx = ipiv  -> rax = info
 *
 *  register map inside the k-loop:
 *   rax : info
 *   r8  : k
 *   r9  : ld = n*8 (row stride in bytes)
 *   r10 : &A[k][0]
 *   r11 : &A[k][k]
 *   rcx : p (pivot row)
 *   r12 : loop counter i
 *   r13 : running row pointer
 *   r15 : loop counter j
 *   rbx : scratch
 */
lu:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	xorl	%eax, %eax			/* info = 0 */
	testq	%rdi, %rdi
	jle	.Lret

	movq	%rdi, %r9
	shlq	$3, %r9				/* ld = n*8 */
	xorl	%r8d, %r8d			/* k = 0 */
	vmovapd	.LCabs(%rip), %xmm7		/* abs mask */

.Lkloop:
	cmpq	%rdi, %r8
	jge	.Lret

	movq	%r8, %r10
	imulq	%r9, %r10
	addq	%rsi, %r10			/* &A[k][0] */
	leaq	(%r10,%r8,8), %r11		/* &A[k][k] */

/* ---- pivot search: smallest i >= k maximizing |A[i][k]| ---- */
	movq	%r8, %rcx			/* p = k */
	movq	%r8, %r12			/* i = k */
	movq	%r11, %r13			/* &A[i][k] */
	vmovsd	(%r13), %xmm0
	vandpd	%xmm7, %xmm0, %xmm0		/* maxval = |A[k][k]| */
.Lpiv:
	incq	%r12
	cmpq	%rdi, %r12
	jge	.Lpivdone
	addq	%r9, %r13
	vmovsd	(%r13), %xmm1
	vandpd	%xmm7, %xmm1, %xmm1
	vcomisd	%xmm0, %xmm1			/* |A[i][k]| ? maxval */
	jbe	.Lpiv				/* not strictly greater (or NaN) */
	vmovapd	%xmm1, %xmm0
	movq	%r12, %rcx
	jmp	.Lpiv
.Lpivdone:
	movq	%rcx, (%rdx,%r8,8)		/* ipiv[k] = p */

/* ---- test A[p][k] != 0 ---- */
	movq	%rcx, %r13
	imulq	%r9, %r13
	addq	%rsi, %r13			/* &A[p][0] */
	vxorpd	%xmm3, %xmm3, %xmm3
	vmovsd	(%r13,%r8,8), %xmm2		/* A[p][k] */
	vucomisd %xmm3, %xmm2
	jp	.Lnonzero			/* NaN -> treat as nonzero */
	je	.Lzero
.Lnonzero:

/* ---- swap rows k and p (all n columns) ---- */
	cmpq	%r8, %rcx
	je	.Lnoswap
	xorl	%r15d, %r15d
.Lsw4:
	leaq	4(%r15), %rbx
	cmpq	%rdi, %rbx
	jg	.Lsw1
	vmovupd	(%r10,%r15,8), %ymm0
	vmovupd	(%r13,%r15,8), %ymm1
	vmovupd	%ymm1, (%r10,%r15,8)
	vmovupd	%ymm0, (%r13,%r15,8)
	movq	%rbx, %r15
	jmp	.Lsw4
.Lsw1:
	cmpq	%rdi, %r15
	jge	.Lnoswap
	vmovsd	(%r10,%r15,8), %xmm0
	vmovsd	(%r13,%r15,8), %xmm1
	vmovsd	%xmm1, (%r10,%r15,8)
	vmovsd	%xmm0, (%r13,%r15,8)
	incq	%r15
	jmp	.Lsw1
.Lnoswap:

/* ---- scale column k below diagonal ---- */
	vmovsd	(%r11), %xmm4			/* pivot = A[k][k] */
	movq	%r8, %r12
	movq	%r11, %r13
.Lsc:
	incq	%r12
	cmpq	%rdi, %r12
	jge	.Lupdate
	addq	%r9, %r13
	vmovsd	(%r13), %xmm0
	vdivsd	%xmm4, %xmm0, %xmm0
	vmovsd	%xmm0, (%r13)
	jmp	.Lsc

.Lzero:
	testq	%rax, %rax
	jne	.Lupdate
	leaq	1(%r8), %rax			/* info = k+1 */

/* ---- trailing submatrix update ---- */
.Lupdate:
	leaq	1(%r8), %r12			/* i = k+1 */
	movq	%r10, %r13
	addq	%r9, %r13			/* &A[i][0] */
.Liloop:
	cmpq	%rdi, %r12
	jge	.Lknext
	vbroadcastsd (%r13,%r8,8), %ymm5	/* A[i][k] */
	leaq	1(%r8), %r15			/* j = k+1 */
.Lj8:
	leaq	8(%r15), %rbx
	cmpq	%rdi, %rbx
	jg	.Lj4
	vmovupd	(%r10,%r15,8), %ymm0
	vmovupd	32(%r10,%r15,8), %ymm2
	vmovupd	(%r13,%r15,8), %ymm1
	vmovupd	32(%r13,%r15,8), %ymm3
	vmulpd	%ymm0, %ymm5, %ymm0
	vmulpd	%ymm2, %ymm5, %ymm2
	vsubpd	%ymm0, %ymm1, %ymm1
	vsubpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm1, (%r13,%r15,8)
	vmovupd	%ymm3, 32(%r13,%r15,8)
	movq	%rbx, %r15
	jmp	.Lj8
.Lj4:
	leaq	4(%r15), %rbx
	cmpq	%rdi, %rbx
	jg	.Lj1
	vmovupd	(%r10,%r15,8), %ymm0
	vmovupd	(%r13,%r15,8), %ymm1
	vmulpd	%ymm0, %ymm5, %ymm0
	vsubpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%r13,%r15,8)
	movq	%rbx, %r15
.Lj1:
	cmpq	%rdi, %r15
	jge	.Ljdone
	vmovsd	(%r10,%r15,8), %xmm0
	vmovsd	(%r13,%r15,8), %xmm1
	vmulsd	%xmm0, %xmm5, %xmm0
	vsubsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r13,%r15,8)
	incq	%r15
	jmp	.Lj1
.Ljdone:
	addq	%r9, %r13
	incq	%r12
	jmp	.Liloop

.Lknext:
	incq	%r8
	jmp	.Lkloop

.Lret:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	lu, .-lu

	.section .note.GNU-stack,"",@progbits
