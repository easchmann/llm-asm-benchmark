/* syrk: void syrk(long n, long m, double alpha, double beta,
 *                 double *C, const double *A)
 *
 * rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 *
 * for (i = 0; i < n; i++) {
 *     for (j = 0; j <= i; j++) C[i*n+j] *= beta;
 *     for (k = 0; k < m; k++)
 *         for (j = 0; j <= i; j++)
 *             C[i*n+j] += alpha * A[i*m+k] * A[j*m+k];
 * }
 *
 * The loops over k and j are interchanged (each C element accumulates its
 * k-terms in the original order, so the floating point result is identical),
 * which allows vectorizing over j.  For a block of j values the needed
 * A[j*m+k] are gathered with strided scalar loads and combined in registers.
 *
 * Register map inside the row loop:
 *   rdi = n          rsi = m          rdx = C + i*n*8 (row base)
 *   rcx = A          r8  = m*8 (row stride of A)   r9 = 3*m*8
 *   r10 = i          r13 = A + i*m*8
 *   rax = &C[i*n+jb] rbp = A + jb*m*8 r14 = i+1-jb (remaining j's)
 *   r11 = p, rbx = q = p+4*stride, r15 = &A[i*m+k], r12 = k countdown
 *   ymm15 = alpha (broadcast), ymm14 = beta (broadcast)
 */
	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	testq	%rdi, %rdi
	jle	.Ldone

	vbroadcastsd	%xmm0, %ymm15		/* alpha in all lanes */
	vbroadcastsd	%xmm1, %ymm14		/* beta  in all lanes */

	movq	%rsi, %r8
	shlq	$3, %r8				/* r8 = m*8 */
	leaq	(%r8,%r8,2), %r9		/* r9 = 3*m*8 */
	xorl	%r10d, %r10d			/* i = 0 */
	movq	%rcx, %r13			/* A + i*m*8 */

/* ------------------------------ row loop ------------------------------ */
.Lrow:
	movq	%rcx, %rbp			/* pbase = A (jb = 0) */
	movq	%rdx, %rax			/* Cptr = &C[i*n] */
	leaq	1(%r10), %r14			/* remaining = i+1 */

/* ------------------------- blocks of 8 columns ------------------------ */
.Lb8:
	cmpq	$8, %r14
	jl	.Lb4

	vmulpd	(%rax), %ymm14, %ymm12		/* c0..3 = beta*C */
	vmulpd	32(%rax), %ymm14, %ymm13	/* c4..7 = beta*C */

	movq	%rbp, %r11			/* p = &A[jb*m] */
	leaq	(%rbp,%r8,4), %rbx		/* q = &A[(jb+4)*m] */
	movq	%r13, %r15			/* ai = &A[i*m] */
	movq	%rsi, %r12			/* k = m */
	testq	%r12, %r12
	jle	.Lk8done
.Lk8:
	vbroadcastsd	(%r15), %ymm0
	vmulpd	%ymm15, %ymm0, %ymm0		/* x = alpha*A[i*m+k] */

	vmovsd	(%r11), %xmm1
	vmovhpd	(%r11,%r8), %xmm1, %xmm1
	vmovsd	(%r11,%r8,2), %xmm2
	vmovhpd	(%r11,%r9), %xmm2, %xmm2
	vinsertf128	$1, %xmm2, %ymm1, %ymm1

	vmovsd	(%rbx), %xmm3
	vmovhpd	(%rbx,%r8), %xmm3, %xmm3
	vmovsd	(%rbx,%r8,2), %xmm4
	vmovhpd	(%rbx,%r9), %xmm4, %xmm4
	vinsertf128	$1, %xmm4, %ymm3, %ymm3

	vmulpd	%ymm0, %ymm1, %ymm1
	vmulpd	%ymm0, %ymm3, %ymm3
	vaddpd	%ymm1, %ymm12, %ymm12
	vaddpd	%ymm3, %ymm13, %ymm13

	addq	$8, %r11
	addq	$8, %rbx
	addq	$8, %r15
	decq	%r12
	jnz	.Lk8
.Lk8done:
	vmovupd	%ymm12, (%rax)
	vmovupd	%ymm13, 32(%rax)
	addq	$64, %rax
	leaq	(%rbp,%r8,8), %rbp		/* pbase += 8 rows */
	subq	$8, %r14
	jmp	.Lb8

/* ------------------------- block of 4 columns ------------------------- */
.Lb4:
	cmpq	$4, %r14
	jl	.Lb1

	vmulpd	(%rax), %ymm14, %ymm12

	movq	%rbp, %r11
	movq	%r13, %r15
	movq	%rsi, %r12
	testq	%r12, %r12
	jle	.Lk4done
.Lk4:
	vbroadcastsd	(%r15), %ymm0
	vmulpd	%ymm15, %ymm0, %ymm0

	vmovsd	(%r11), %xmm1
	vmovhpd	(%r11,%r8), %xmm1, %xmm1
	vmovsd	(%r11,%r8,2), %xmm2
	vmovhpd	(%r11,%r9), %xmm2, %xmm2
	vinsertf128	$1, %xmm2, %ymm1, %ymm1

	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm12, %ymm12

	addq	$8, %r11
	addq	$8, %r15
	decq	%r12
	jnz	.Lk4
.Lk4done:
	vmovupd	%ymm12, (%rax)
	addq	$32, %rax
	leaq	(%rbp,%r8,4), %rbp
	subq	$4, %r14

/* ---------------------------- scalar tail ----------------------------- */
.Lb1:
	testq	%r14, %r14
	jle	.Lrowdone
.Lb1loop:
	vmulsd	(%rax), %xmm14, %xmm12		/* c = beta*C[i*n+j] */

	movq	%rbp, %r11			/* &A[j*m] */
	movq	%r13, %r15			/* &A[i*m] */
	movq	%rsi, %r12
	testq	%r12, %r12
	jle	.Lk1done
.Lk1:
	vmovsd	(%r15), %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0		/* x = alpha*A[i*m+k] */
	vmulsd	(%r11), %xmm0, %xmm0		/* x * A[j*m+k] */
	vaddsd	%xmm0, %xmm12, %xmm12
	addq	$8, %r11
	addq	$8, %r15
	decq	%r12
	jnz	.Lk1
.Lk1done:
	vmovsd	%xmm12, (%rax)
	addq	$8, %rax
	addq	%r8, %rbp			/* next row of A */
	decq	%r14
	jnz	.Lb1loop

.Lrowdone:
	addq	%r8, %r13			/* A + (i+1)*m*8 */
	leaq	(%rdx,%rdi,8), %rdx		/* C + (i+1)*n*8 */
	incq	%r10
	cmpq	%rdi, %r10
	jl	.Lrow

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	syrk, .-syrk
	.section	.note.GNU-stack,"",@progbits
