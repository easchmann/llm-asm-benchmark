/* LU decomposition with partial pivoting (right-looking, unblocked)
 *
 *   long lu(long n, double *A, long *ipiv)
 *
 *   rdi = n, rsi = A, rdx = ipiv  ->  rax = info
 *
 * x86-64 System V, GNU as, AT&T syntax.  Uses SSE2/AVX/AVX2 only (no FMA,
 * so the arithmetic matches the plain a - b*c reference expression).
 * call-id: 013136
 */

	.section .rodata
	.align 16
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

	xorl	%eax, %eax			/* info = 0                  */
	vmovapd	.LCabs(%rip), %xmm14		/* abs-value mask (kept live) */
	movq	%rdi, %r9
	shlq	$3, %r9				/* r9 = row stride in bytes  */
	xorq	%rcx, %rcx			/* k = 0                     */
	testq	%rdi, %rdi
	jle	.Ldone

/* ======================= loop over columns k ========================== */
.Lkloop:
	movq	%rcx, %r10
	imulq	%r9, %r10
	leaq	(%rsi,%r10), %r11		/* r11 = &A[k][0]            */
	leaq	(%r11,%rcx,8), %r12		/* r12 = &A[k][k]            */

/* ---------------------- pivot search (column k) ----------------------- */
	movq	%rcx, %rbx			/* p = k                     */
	vmovsd	(%r12), %xmm0
	vandpd	%xmm14, %xmm0, %xmm0		/* best = |A[k][k]|          */
	movq	%rcx, %r13			/* i = k                     */
	movq	%r12, %r14			/* &A[i][k]                  */
.Lpiv:
	incq	%r13
	cmpq	%rdi, %r13
	jge	.Lpivend
	addq	%r9, %r14
	vmovsd	(%r14), %xmm1
	vandpd	%xmm14, %xmm1, %xmm1
	vucomisd %xmm0, %xmm1			/* |A[i][k]| ? best          */
	jbe	.Lpiv				/* (unordered also skips)    */
	vmovapd	%xmm1, %xmm0
	movq	%r13, %rbx			/* p = i                     */
	jmp	.Lpiv
.Lpivend:
	movq	%rbx, (%rdx,%rcx,8)		/* ipiv[k] = p               */

/* ------------------------- test pivot != 0 ---------------------------- */
	movq	%rbx, %r15
	imulq	%r9, %r15
	addq	%rsi, %r15			/* r15 = &A[p][0]            */
	vmovsd	(%r15,%rcx,8), %xmm0		/* A[p][k]                   */
	vxorpd	%xmm1, %xmm1, %xmm1
	vucomisd %xmm1, %xmm0
	jp	.Lnonzero			/* NaN -> treat as nonzero   */
	jne	.Lnonzero

	/* singular column: record first failing index */
	testq	%rax, %rax
	jnz	.Lupdate
	leaq	1(%rcx), %rax
	jmp	.Lupdate

/* -------------------- swap rows k and p (n elements) ------------------ */
.Lnonzero:
	cmpq	%rcx, %rbx
	je	.Lnoswap
	movq	%rdi, %r8
	movq	%r11, %r13			/* row k                     */
	movq	%r15, %r14			/* row p                     */
.Lsw4:
	cmpq	$4, %r8
	jl	.Lsw1
	vmovupd	(%r13), %ymm0
	vmovupd	(%r14), %ymm1
	vmovupd	%ymm1, (%r13)
	vmovupd	%ymm0, (%r14)
	addq	$32, %r13
	addq	$32, %r14
	subq	$4, %r8
	jmp	.Lsw4
.Lsw1:
	testq	%r8, %r8
	jz	.Lnoswap
.Lsw1loop:
	vmovsd	(%r13), %xmm0
	vmovsd	(%r14), %xmm1
	vmovsd	%xmm1, (%r13)
	vmovsd	%xmm0, (%r14)
	addq	$8, %r13
	addq	$8, %r14
	decq	%r8
	jnz	.Lsw1loop

/* ---------------- scale column k below the diagonal ------------------- */
.Lnoswap:
	movq	%rdi, %r8
	subq	%rcx, %r8
	decq	%r8				/* m = n - k - 1             */
	jle	.Lnextk
	vmovsd	(%r12), %xmm2			/* A[k][k] (after the swap)  */
	leaq	(%r12,%r9), %r13		/* &A[k+1][k]                */
	movq	%r8, %r10
.Lscale:
	vmovsd	(%r13), %xmm1
	vdivsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%r13)
	addq	%r9, %r13
	decq	%r10
	jnz	.Lscale

/* ------------- rank-1 update of the trailing submatrix ---------------- */
.Lupdate:
	movq	%rdi, %r8
	subq	%rcx, %r8
	decq	%r8				/* m = n - k - 1             */
	jle	.Lnextk
	leaq	(%r12,%r9), %r13		/* &A[k+1][k]                */
	leaq	8(%r12), %rbx			/* &A[k][k+1]                */
	movq	%r8, %rbp			/* remaining rows            */
.Lrow:
	vbroadcastsd (%r13), %ymm15		/* l = A[i][k]               */
	leaq	8(%r13), %r10			/* &A[i][k+1]                */
	movq	%rbx, %r11			/* &A[k][k+1]                */
	movq	%r8, %r15			/* columns left              */
.Lj8:
	cmpq	$8, %r15
	jl	.Lj4
	vmovupd	(%r10), %ymm1
	vmovupd	32(%r10), %ymm3
	vmulpd	(%r11), %ymm15, %ymm2
	vmulpd	32(%r11), %ymm15, %ymm4
	vsubpd	%ymm2, %ymm1, %ymm1
	vsubpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm1, (%r10)
	vmovupd	%ymm3, 32(%r10)
	addq	$64, %r10
	addq	$64, %r11
	subq	$8, %r15
	jmp	.Lj8
.Lj4:
	cmpq	$4, %r15
	jl	.Lj1
	vmovupd	(%r10), %ymm1
	vmulpd	(%r11), %ymm15, %ymm2
	vsubpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%r10)
	addq	$32, %r10
	addq	$32, %r11
	subq	$4, %r15
.Lj1:
	testq	%r15, %r15
	jz	.Ljdone
.Lj1loop:
	vmovsd	(%r10), %xmm1
	vmulsd	(%r11), %xmm15, %xmm2
	vsubsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%r10)
	addq	$8, %r10
	addq	$8, %r11
	decq	%r15
	jnz	.Lj1loop
.Ljdone:
	addq	%r9, %r13			/* next row                  */
	decq	%rbp
	jnz	.Lrow

.Lnextk:
	incq	%rcx
	cmpq	%rdi, %rcx
	jl	.Lkloop

.Ldone:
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
