/*
 * void bicg(long m, long n, const double *A, double *s,
 *           double *q, const double *p, const double *r)
 *
 * A is n x m, row-major: A(i,j) = A[i*m + j].
 *   s[j] = sum_i A(i,j)*r[i]      (s has m elements)
 *   q[i] = sum_j A(i,j)*p[j]      (q has n elements)
 *
 * Single streaming pass over A: for every element A(i,j) both
 *   s[j] += A(i,j)*r[i]   and   q[i] += A(i,j)*p[j]
 * are updated.  s is explicitly zeroed first (it is output-only).
 *
 * SysV AMD64: rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p,
 *             8(%rsp) = r at entry.
 */

	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	/* read the 7th argument before the pushes */
	movq	8(%rsp), %r11			/* r */

	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r15			/* m (constant) */
	movq	%rsi, %rdi			/* n -> rows-remaining counter */
	movq	%rdx, %rbx			/* A: base of current row */
	movq	%rcx, %r12			/* s (constant) */
	movq	%r9,  %r13			/* p (constant) */
	movq	%r8,  %r14			/* q cursor */

	/* byte limits, constant for the whole function */
	movq	%r15, %rax
	andq	$-16, %rax
	shlq	$3, %rax			/* L1 = (m & ~15)*8 : 16-wide loop  */
	movq	%r15, %rdx
	andq	$-4, %rdx
	shlq	$3, %rdx			/* L2 = (m & ~3)*8  :  4-wide loop  */
	movq	%r15, %rsi
	shlq	$3, %rsi			/* L3 = m*8         : scalar loop  */
						/*      (= A row stride in bytes)  */

	/* ---------------- zero s (m doubles at s, output-only) ---------- */
	vxorpd	%ymm9, %ymm9, %ymm9
	xorl	%ecx, %ecx
.Lzvec:
	cmpq	%rdx, %rcx			/* up to (m & ~3) doubles */
	jae	.Lzsc
	vmovupd	%ymm9, (%r12,%rcx)
	addq	$32, %rcx
	jmp	.Lzvec
.Lzsc:
	cmpq	%rsi, %rcx			/* remaining m & 3 doubles */
	jae	.Lrow
	movq	$0, (%r12,%rcx)
	addq	$8, %rcx
	jmp	.Lzsc

	/* ---------------- main row loop: i = 0 .. n-1 ------------------- */
.Lrow:
	vbroadcastsd (%r11), %ymm0		/* r[i] -> 4 lanes */
	vxorpd	%ymm1, %ymm1, %ymm1		/* q accumulators  */
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm4, %ymm4, %ymm4
	vxorpd	%xmm11, %xmm11, %xmm11		/* scalar q accum  */

	xorl	%ecx, %ecx			/* byte offset j*8 inside row */

	/* --- inner loop 1: 4 x 4 doubles per iteration (16 doubles) ------ */
.LL1:
	cmpq	%rax, %rcx
	jae	.LL2
	/* group 0, offset 0 */
	vmovupd	 0(%rbx,%rcx), %ymm5
	vmovupd	 0(%r13,%rcx), %ymm6
	vmulpd	%ymm0, %ymm5, %ymm7		/* A*r[i]  */
	vmulpd	%ymm6, %ymm5, %ymm5		/* A*p[j]  */
	vaddpd	 0(%r12,%rcx), %ymm7, %ymm7
	vmovupd	%ymm7,  0(%r12,%rcx)		/* s[j] += A*r[i] */
	vaddpd	%ymm5, %ymm1, %ymm1
	/* group 1, offset 32 */
	vmovupd	32(%rbx,%rcx), %ymm5
	vmovupd	32(%r13,%rcx), %ymm6
	vmulpd	%ymm0, %ymm5, %ymm7
	vmulpd	%ymm6, %ymm5, %ymm5
	vaddpd	32(%r12,%rcx), %ymm7, %ymm7
	vmovupd	%ymm7, 32(%r12,%rcx)
	vaddpd	%ymm5, %ymm2, %ymm2
	/* group 2, offset 64 */
	vmovupd	64(%rbx,%rcx), %ymm5
	vmovupd	64(%r13,%rcx), %ymm6
	vmulpd	%ymm0, %ymm5, %ymm7
	vmulpd	%ymm6, %ymm5, %ymm5
	vaddpd	64(%r12,%rcx), %ymm7, %ymm7
	vmovupd	%ymm7, 64(%r12,%rcx)
	vaddpd	%ymm5, %ymm3, %ymm3
	/* group 3, offset 96 */
	vmovupd	96(%rbx,%rcx), %ymm5
	vmovupd	96(%r13,%rcx), %ymm6
	vmulpd	%ymm0, %ymm5, %ymm7
	vmulpd	%ymm6, %ymm5, %ymm5
	vaddpd	96(%r12,%rcx), %ymm7, %ymm7
	vmovupd	%ymm7, 96(%r12,%rcx)
	vaddpd	%ymm5, %ymm4, %ymm4

	addq	$128, %rcx
	jmp	.LL1

	/* --- inner loop 2: 4 doubles per iteration ---------------------- */
.LL2:
	cmpq	%rdx, %rcx
	jae	.LL3
	vmovupd	(%rbx,%rcx), %ymm5
	vmovupd	(%r13,%rcx), %ymm6
	vmulpd	%ymm0, %ymm5, %ymm7
	vmulpd	%ymm6, %ymm5, %ymm5
	vaddpd	(%r12,%rcx), %ymm7, %ymm7
	vmovupd	%ymm7, (%r12,%rcx)
	vaddpd	%ymm5, %ymm1, %ymm1
	addq	$32, %rcx
	jmp	.LL2

	/* --- inner loop 3: scalar tail (m & 3 elements) ----------------- */
.LL3:
	cmpq	%rsi, %rcx
	jae	.Lreduce
	vmovsd	(%rbx,%rcx), %xmm5
	vmovsd	(%r13,%rcx), %xmm6
	vmulsd	%xmm0, %xmm5, %xmm7		/* A*r[i] (low lane of %ymm0) */
	vmulsd	%xmm6, %xmm5, %xmm5		/* A*p[j] */
	vaddsd	(%r12,%rcx), %xmm7, %xmm7
	vmovsd	%xmm7, (%r12,%rcx)		/* s[j] += A*r[i] */
	vaddsd	%xmm5, %xmm11, %xmm11
	addq	$8, %rcx
	jmp	.LL3

	/* --- reduce the 16 partial sums into q[i] ----------------------- */
.Lreduce:
	vaddpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm4, %ymm1, %ymm1
	vextractf128 $1, %ymm1, %xmm8
	vaddpd	%xmm8, %xmm1, %xmm1
	vpermilpd $1, %xmm1, %xmm8
	vaddsd	%xmm8, %xmm1, %xmm1
	vaddsd	%xmm11, %xmm1, %xmm1
	vmovsd	%xmm1, (%r14)			/* q[i] = ... (output only) */

	/* --- next row --------------------------------------------------- */
	addq	%rsi, %rbx			/* A row stride = m*8 = L3 */
	addq	$8, %r14
	addq	$8, %r11
	decq	%rdi
	jnz	.Lrow

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	bicg, .-bicg

	.section .note.GNU-stack,"",@progbits
