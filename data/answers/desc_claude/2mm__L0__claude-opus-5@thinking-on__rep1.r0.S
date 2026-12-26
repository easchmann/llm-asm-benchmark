/* mm2: tmp = alpha*A*B ; D = beta*D + tmp*C
 *
 * void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * rdi=ni rsi=nj rdx=nk rcx=nl xmm0=alpha xmm1=beta r8=tmp r9=A
 * stack: B, C, D
 *
 * Loops are interchanged to (i,k,j) so that each output element still
 * accumulates its terms in increasing k order -> bitwise identical results.
 */
	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	/* ret addr at 48(%rsp): B=56, C=64, D=72 */
	movq	56(%rsp), %r10		/* B */
	movq	64(%rsp), %r11		/* C */
	movq	72(%rsp), %rbx		/* D */

	pushq	%rdi			/* keep ni at 0(%rsp) */

	vbroadcastsd	%xmm0, %ymm13	/* alpha x4 */
	vbroadcastsd	%xmm1, %ymm14	/* beta  x4 */

	shlq	$3, %rsi		/* rsi = nj*8 */
	shlq	$3, %rdx		/* rdx = nk*8 */
	shlq	$3, %rcx
	movq	%rcx, %rbp		/* rbp = nl*8 */

/* ---------------- phase 1: tmp[i][j] = sum_k (alpha*A[i][k])*B[k][j] ------- */
	movq	%rdi, %r15		/* i counter */
	leaq	(%r8,%rsi), %r13	/* r13 = end of current tmp row  */
	movq	%r9, %r14		/* r14 = start of current A row   */

.L1i:
	/* --- zero the tmp row: offsets rdi in [-nj*8, 0) relative to r13 --- */
	vxorpd	%xmm0, %xmm0, %xmm0
	movq	%rsi, %rdi
	negq	%rdi
.L1z4:
	cmpq	$-32, %rdi
	jg	.L1z1
	vmovupd	%ymm0, (%r13,%rdi)
	addq	$32, %rdi
	jmp	.L1z4
.L1z1:
	testq	%rdi, %rdi
	je	.L1zd
.L1z1l:
	vmovsd	%xmm0, (%r13,%rdi)
	addq	$8, %rdi
	jne	.L1z1l
.L1zd:
	/* --- k loop --- */
	leaq	(%r14,%rdx), %r12	/* end of A row (= next A row) */
	movq	%r14, %rax		/* A element pointer */
	leaq	(%r10,%rsi), %rcx	/* end of B row k (k = 0) */
.L1k:
	vbroadcastsd	(%rax), %ymm0
	vmulpd	%ymm13, %ymm0, %ymm0	/* s = alpha * A[i][k] */
	movq	%rsi, %rdi
	negq	%rdi
.L1j16:
	cmpq	$-128, %rdi
	jg	.L1j4
	vmovupd	(%rcx,%rdi), %ymm1
	vmovupd	32(%rcx,%rdi), %ymm2
	vmovupd	64(%rcx,%rdi), %ymm3
	vmovupd	96(%rcx,%rdi), %ymm4
	vmulpd	%ymm0, %ymm1, %ymm1
	vmulpd	%ymm0, %ymm2, %ymm2
	vmulpd	%ymm0, %ymm3, %ymm3
	vmulpd	%ymm0, %ymm4, %ymm4
	vaddpd	(%r13,%rdi), %ymm1, %ymm1
	vaddpd	32(%r13,%rdi), %ymm2, %ymm2
	vaddpd	64(%r13,%rdi), %ymm3, %ymm3
	vaddpd	96(%r13,%rdi), %ymm4, %ymm4
	vmovupd	%ymm1, (%r13,%rdi)
	vmovupd	%ymm2, 32(%r13,%rdi)
	vmovupd	%ymm3, 64(%r13,%rdi)
	vmovupd	%ymm4, 96(%r13,%rdi)
	addq	$128, %rdi
	jmp	.L1j16
.L1j4:
	cmpq	$-32, %rdi
	jg	.L1j1
	vmovupd	(%rcx,%rdi), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%r13,%rdi), %ymm1, %ymm1
	vmovupd	%ymm1, (%r13,%rdi)
	addq	$32, %rdi
	jmp	.L1j4
.L1j1:
	testq	%rdi, %rdi
	je	.L1jd
.L1j1l:
	vmovsd	(%rcx,%rdi), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%r13,%rdi), %xmm1, %xmm1
	vmovsd	%xmm1, (%r13,%rdi)
	addq	$8, %rdi
	jne	.L1j1l
.L1jd:
	addq	%rsi, %rcx		/* next B row */
	addq	$8, %rax		/* next A element */
	cmpq	%r12, %rax
	jb	.L1k

	movq	%r12, %r14		/* next A row */
	addq	%rsi, %r13		/* next tmp row */
	decq	%r15
	jne	.L1i

/* ---------------- phase 2: D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j] */
	movq	(%rsp), %r15		/* i counter = ni */
	leaq	(%r8,%rsi), %r13	/* end of current tmp row */
	leaq	(%rbx,%rbp), %r14	/* end of current D row   */

.L2i:
	/* --- D row *= beta --- */
	movq	%rbp, %rdi
	negq	%rdi
.L2s4:
	cmpq	$-32, %rdi
	jg	.L2s1
	vmulpd	(%r14,%rdi), %ymm14, %ymm0
	vmovupd	%ymm0, (%r14,%rdi)
	addq	$32, %rdi
	jmp	.L2s4
.L2s1:
	testq	%rdi, %rdi
	je	.L2sd
.L2s1l:
	vmulsd	(%r14,%rdi), %xmm14, %xmm0
	vmovsd	%xmm0, (%r14,%rdi)
	addq	$8, %rdi
	jne	.L2s1l
.L2sd:
	/* --- k loop over nj --- */
	movq	%r13, %rax
	subq	%rsi, %rax		/* tmp element pointer */
	leaq	(%r11,%rbp), %rcx	/* end of C row k (k = 0) */
.L2k:
	vbroadcastsd	(%rax), %ymm0	/* s = tmp[i][k] */
	movq	%rbp, %rdi
	negq	%rdi
.L2j16:
	cmpq	$-128, %rdi
	jg	.L2j4
	vmovupd	(%rcx,%rdi), %ymm1
	vmovupd	32(%rcx,%rdi), %ymm2
	vmovupd	64(%rcx,%rdi), %ymm3
	vmovupd	96(%rcx,%rdi), %ymm4
	vmulpd	%ymm0, %ymm1, %ymm1
	vmulpd	%ymm0, %ymm2, %ymm2
	vmulpd	%ymm0, %ymm3, %ymm3
	vmulpd	%ymm0, %ymm4, %ymm4
	vaddpd	(%r14,%rdi), %ymm1, %ymm1
	vaddpd	32(%r14,%rdi), %ymm2, %ymm2
	vaddpd	64(%r14,%rdi), %ymm3, %ymm3
	vaddpd	96(%r14,%rdi), %ymm4, %ymm4
	vmovupd	%ymm1, (%r14,%rdi)
	vmovupd	%ymm2, 32(%r14,%rdi)
	vmovupd	%ymm3, 64(%r14,%rdi)
	vmovupd	%ymm4, 96(%r14,%rdi)
	addq	$128, %rdi
	jmp	.L2j16
.L2j4:
	cmpq	$-32, %rdi
	jg	.L2j1
	vmovupd	(%rcx,%rdi), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%r14,%rdi), %ymm1, %ymm1
	vmovupd	%ymm1, (%r14,%rdi)
	addq	$32, %rdi
	jmp	.L2j4
.L2j1:
	testq	%rdi, %rdi
	je	.L2jd
.L2j1l:
	vmovsd	(%rcx,%rdi), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%r14,%rdi), %xmm1, %xmm1
	vmovsd	%xmm1, (%r14,%rdi)
	addq	$8, %rdi
	jne	.L2j1l
.L2jd:
	addq	%rbp, %rcx		/* next C row */
	addq	$8, %rax		/* next tmp element */
	cmpq	%r13, %rax
	jb	.L2k

	addq	%rsi, %r13		/* next tmp row */
	addq	%rbp, %r14		/* next D row   */
	decq	%r15
	jne	.L2i

	vzeroupper
	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	mm2, .-mm2
	.section	.note.GNU-stack,"",@progbits
