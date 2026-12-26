/* jacobi1d.S - x86-64 (System V ABI), AT&T syntax, AVX */

	.file	"jacobi1d.S"
	.text
	.p2align	4
	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	testq	%rdi, %rdi		/* tsteps <= 0 -> return immediately */
	jle	.Lfinished

	vmovsd		.Lconst3(%rip), %xmm3
	vbroadcastsd	%xmm3, %ymm3		/* 3.0 in all four lanes / xmm3 lane 0 */

	.p2align	4
.Ltstep:
	/* ================================================================
	 *  half step 1:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ,  i = 1..n-2
	 * ============================================================== */
	leaq	-2(%rsi), %r8		/* r8 = n-2 : number of interior points */
	movq	%r8, %r9
	shrq	$2, %r9			/* r9 = (n-2)/4 full vectors */
	jz	.Ltail_a

	movq	%rdx, %rax		/* rax  = &A[0]  -> in[i-1] */
	leaq	8(%rdx), %r10		/* r10  = &A[1]  -> in[i]   */
	leaq	16(%rdx), %r11		/* r11  = &A[2]  -> in[i+1] */
	leaq	8(%rcx), %r8		/* r8   = &B[1]  -> out[i]  */

	.p2align	4
.Lvec_a:
	vmovupd	(%rax), %ymm0
	vaddpd	(%r10), %ymm0, %ymm0
	vaddpd	(%r11), %ymm0, %ymm0
	vdivpd	%ymm3, %ymm0, %ymm0
	vmovupd	%ymm0, (%r8)
	addq	$32, %rax
	addq	$32, %r10
	addq	$32, %r11
	addq	$32, %r8
	decq	%r9
	jnz	.Lvec_a

	/* leftover T = (n-2) % 4 points: the last T interior points,
	   starting at index i = n-1-T                                    */
.Ltail_a:
	leaq	-2(%rsi), %r8
	andq	$3, %r8			/* r8 = T */
	jz	.Lhalf2
	movq	%r8, %r9		/* counter = T */
	shlq	$3, %r8			/* r8 = 8*T */
	leaq	-8(%rcx,%rsi,8), %r10	/* &B[n-1] */
	subq	%r8, %r10		/* &B[n-1-T] = &B[i] */
	leaq	-16(%rdx,%rsi,8), %rax	/* &A[n-2] */
	subq	%r8, %rax		/* &A[n-2-T] = &A[i-1] */

	.p2align	4
.Lsca_a:
	vmovsd	(%rax), %xmm0
	vaddsd	8(%rax), %xmm0, %xmm0
	vaddsd	16(%rax), %xmm0, %xmm0
	vdivsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, (%r10)
	addq	$8, %rax
	addq	$8, %r10
	decq	%r9
	jnz	.Lsca_a

	/* ================================================================
	 *  half step 2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ,  i = 1..n-2
	 * ============================================================== */
.Lhalf2:
	leaq	-2(%rsi), %r8
	movq	%r8, %r9
	shrq	$2, %r9
	jz	.Ltail_b

	movq	%rcx, %rax		/* source is B, destination is A */
	leaq	8(%rcx), %r10
	leaq	16(%rcx), %r11
	leaq	8(%rdx), %r8

	.p2align	4
.Lvec_b:
	vmovupd	(%rax), %ymm0
	vaddpd	(%r10), %ymm0, %ymm0
	vaddpd	(%r11), %ymm0, %ymm0
	vdivpd	%ymm3, %ymm0, %ymm0
	vmovupd	%ymm0, (%r8)
	addq	$32, %rax
	addq	$32, %r10
	addq	$32, %r11
	addq	$32, %r8
	decq	%r9
	jnz	.Lvec_b

.Ltail_b:
	leaq	-2(%rsi), %r8
	andq	$3, %r8
	jz	.Lnext
	movq	%r8, %r9
	shlq	$3, %r8
	leaq	-8(%rdx,%rsi,8), %r10	/* &A[n-1] - 8*T = &A[i] */
	subq	%r8, %r10
	leaq	-16(%rcx,%rsi,8), %rax	/* &B[n-2] - 8*T = &B[i-1] */
	subq	%r8, %rax

	.p2align	4
.Lsca_b:
	vmovsd	(%rax), %xmm0
	vaddsd	8(%rax), %xmm0, %xmm0
	vaddsd	16(%rax), %xmm0, %xmm0
	vdivsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, (%r10)
	addq	$8, %rax
	addq	$8, %r10
	decq	%r9
	jnz	.Lsca_b

.Lnext:
	decq	%rdi			/* next time step */
	jnz	.Ltstep

.Lfinished:
	vzeroupper
	ret

	.size	jacobi1d, .-jacobi1d

	.section	.rodata
	.p2align	5
.Lconst3:
	.quad	0x4008000000000000	/* 3.0 */
