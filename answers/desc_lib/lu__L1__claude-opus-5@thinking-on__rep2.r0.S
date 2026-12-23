/* lu.S - LU decomposition with partial pivoting (row-major, doubles)
 *
 *   long lu(long n, double *A, long *ipiv)
 *
 * SysV x86-64: rdi = n, rsi = A, rdx = ipiv, return in rax.
 *
 * All FP instructions are VEX-encoded (AVX/AVX2) to avoid AVX<->SSE
 * transition penalties.  No FMA is used so that the arithmetic matches
 * a plain C reference ( A[i][j] - A[i][k]*A[k][j] ) bit for bit.
 */

	.section .rodata
	.align	32
.LCabs:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff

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

	/* register map:
	 *   rdi = n
	 *   rsi = A (base, kept untouched)
	 *   rdx = ipiv
	 *   rcx = k
	 *   r8  = info
	 *   r9  = stride in bytes = n*8
	 *   r11 = &A[k][k]
	 *   r12 = &A[k][0]
	 */
	xorl	%r8d, %r8d		/* info = 0            */
	movq	%rdi, %r9
	shlq	$3, %r9			/* stride = n*8        */
	xorl	%ecx, %ecx		/* k = 0               */
	movq	%rsi, %r11		/* &A[0][0]            */
	movq	%rsi, %r12		/* &A[0][0]            */

/* ------------------------------------------------------------------ */
.Lkloop:
	cmpq	%rdi, %rcx
	jge	.Ldone

	/* ---------------- pivot search: p = argmax_{i>=k} |A[i][k]| --- */
	movq	%rcx, %rax		/* p = k                       */
	vmovsd	(%r11), %xmm0
	vandpd	.LCabs(%rip), %xmm0, %xmm0	/* maxval = |A[k][k]|  */
	movq	%rcx, %rbx		/* i = k                       */
	movq	%r11, %r13		/* &A[i][k]                    */
.Lpivloop:
	incq	%rbx
	cmpq	%rdi, %rbx
	jge	.Lpivdone
	addq	%r9, %r13
	vmovsd	(%r13), %xmm1
	vandpd	.LCabs(%rip), %xmm1, %xmm1
	vcomisd	%xmm0, %xmm1		/* |A[i][k]| ? maxval          */
	jbe	.Lpivloop		/* (also taken for NaN)        */
	vmovapd	%xmm1, %xmm0
	movq	%rbx, %rax		/* p = i                       */
	jmp	.Lpivloop
.Lpivdone:
	movq	%rax, (%rdx,%rcx,8)	/* ipiv[k] = p                 */

	/* |A[p][k]| == 0  <=>  bit pattern of the masked value is 0 */
	vmovq	%xmm0, %rbx
	testq	%rbx, %rbx
	jz	.Lzeropivot

	/* ---------------- swap rows k and p (all n columns) ---------- */
	cmpq	%rcx, %rax
	je	.Lnoswap
	movq	%rax, %r13
	subq	%rcx, %r13
	imulq	%r9, %r13
	addq	%r12, %r13		/* &A[p][0]                    */
	movq	%r12, %r14		/* &A[k][0]                    */
	movq	%rdi, %r10		/* n columns                   */
.Lswaploop:
	vmovsd	(%r14), %xmm1
	vmovsd	(%r13), %xmm2
	vmovsd	%xmm2, (%r14)
	vmovsd	%xmm1, (%r13)
	addq	$8, %r14
	addq	$8, %r13
	decq	%r10
	jnz	.Lswaploop
.Lnoswap:

	/* ---------------- scale column below the diagonal ------------ */
	movq	%rdi, %r10
	subq	%rcx, %r10
	decq	%r10			/* cnt = n-1-k                 */
	jle	.Lupdate
	vmovsd	(%r11), %xmm3		/* pivot = A[k][k]             */
	movq	%r11, %r13
.Ldivloop:
	addq	%r9, %r13
	vmovsd	(%r13), %xmm1
	vdivsd	%xmm3, %xmm1, %xmm1
	vmovsd	%xmm1, (%r13)
	decq	%r10
	jnz	.Ldivloop
	jmp	.Lupdate

.Lzeropivot:
	testq	%r8, %r8
	jnz	.Lupdate
	leaq	1(%rcx), %r8		/* info = k+1                  */

/* ---------------- trailing submatrix update ------------------------ */
.Lupdate:
	movq	%rdi, %r15
	subq	%rcx, %r15
	decq	%r15			/* m = n-1-k                   */
	jle	.Lnextk

	leaq	8(%r11), %r13		/* src base = &A[k][k+1]       */
	movq	%r11, %r14		/* &A[i][k], i starts at k     */
	movq	%r15, %r10		/* row counter = m             */

.Lrowloop:
	addq	%r9, %r14		/* &A[i][k]                    */
	vbroadcastsd (%r14), %ymm0	/* ymm0 = A[i][k] x4           */
	leaq	8(%r14), %rbp		/* dst = &A[i][k+1]            */
	movq	%r13, %rbx		/* src = &A[k][k+1]            */
	movq	%r15, %rax		/* j counter                   */

.Lj8:
	cmpq	$8, %rax
	jb	.Lj4
	vmovupd	(%rbx), %ymm1
	vmovupd	32(%rbx), %ymm3
	vmulpd	%ymm0, %ymm1, %ymm1
	vmulpd	%ymm0, %ymm3, %ymm3
	vmovupd	(%rbp), %ymm2
	vmovupd	32(%rbp), %ymm4
	vsubpd	%ymm1, %ymm2, %ymm2
	vsubpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm2, (%rbp)
	vmovupd	%ymm4, 32(%rbp)
	addq	$64, %rbx
	addq	$64, %rbp
	subq	$8, %rax
	jmp	.Lj8

.Lj4:
	cmpq	$4, %rax
	jb	.Lj1
	vmovupd	(%rbx), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%rbp), %ymm2
	vsubpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rbp)
	addq	$32, %rbx
	addq	$32, %rbp
	subq	$4, %rax

.Lj1:
	testq	%rax, %rax
	jz	.Lrowend
.Lj1loop:
	vmovsd	(%rbx), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%rbp), %xmm2
	vsubsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rbp)
	addq	$8, %rbx
	addq	$8, %rbp
	decq	%rax
	jnz	.Lj1loop

.Lrowend:
	decq	%r10
	jnz	.Lrowloop

/* ------------------------------------------------------------------ */
.Lnextk:
	incq	%rcx
	addq	%r9, %r12		/* &A[k][0]  += n*8            */
	addq	%r9, %r11
	addq	$8, %r11		/* &A[k][k]  += (n+1)*8        */
	jmp	.Lkloop

.Ldone:
	movq	%r8, %rax		/* return info                 */
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	lu, .-lu
	.section	.note.GNU-stack,"",@progbits
