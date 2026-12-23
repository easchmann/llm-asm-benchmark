/* heat3d - PolyBench-style 3D heat stencil, x86-64 / AVX
 *
 *  void heat3d(long tsteps, long n, double *A, double *B)
 *
 *  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 *  for (t = 0; t < tsteps; t++) {
 *      for (i=1;i<n-1;i++) for (j=1;j<n-1;j++) for (k=1;k<n-1;k++)
 *          B[i][j][k] = 0.125*(A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k])
 *                     + 0.125*(A[i][j+1][k] - 2*A[i][j][k] + A[i][j-1][k])
 *                     + 0.125*(A[i][j][k+1] - 2*A[i][j][k] + A[i][j][k-1])
 *                     + A[i][j][k];
 *      ... same from B into A ...
 *  }
 *
 *  The arithmetic is performed in exactly the same order as the scalar
 *  reference (no FMA is used), so the results are bit-identical.
 *
 * Register usage inside the kernel:
 *   rbx : remaining tsteps              rbp : half-step counter (2,1)
 *   r8  : src base                      r9  : dst base
 *   r10 : n*8  (j stride, bytes)        r11 : n*n*8 (i stride, bytes)
 *   rsi : cnt = n-2
 *   r12 : i counter                     r13 : j counter
 *   r14 : src row pointer -> (i,j,1)    r15 : dst row pointer -> (i,j,1)
 *   rcx : src cursor  = &src(i,j,k)
 *   rdi : aux cursor  = rcx - n*n*8 - n*8
 *         so   (rdi + r10) = &src(i-1,j,k),  (rdi + r11) = &src(i,j-1,k)
 *   rdx : dst cursor
 *   rax : remaining k elements
 *   ymm9: 0.125 broadcast
 */

	.text
	.globl	heat3d
	.type	heat3d, @function
	.align	16
heat3d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbx			/* tsteps            */
	movq	%rdx, %r8			/* src = A           */
	movq	%rcx, %r9			/* dst = B           */

	cmpq	$3, %rsi
	jl	.Lret				/* nothing to do     */
	testq	%rbx, %rbx
	jle	.Lret

	movq	%rsi, %r10
	shlq	$3, %r10			/* n*8               */
	movq	%rsi, %r11
	imulq	%rsi, %r11
	shlq	$3, %r11			/* n*n*8             */
	subq	$2, %rsi			/* cnt = n-2         */

	vbroadcastsd	.LC0(%rip), %ymm9	/* 0.125             */

/* ------------------------------------------------------------------ */
.Ltstep:
	movl	$2, %ebp			/* two half steps    */
.Lhalf:
	/* byte offset of element (1,1,1) = (n*n + n + 1)*8 */
	leaq	(%r11,%r10), %rax
	addq	$8, %rax
	leaq	(%r8,%rax), %r14		/* src -> (1,1,1)    */
	leaq	(%r9,%rax), %r15		/* dst -> (1,1,1)    */

	movq	%rsi, %r12			/* i = cnt           */
	.align	16
.Li:
	movq	%rsi, %r13			/* j = cnt           */
	.align	16
.Lj:
	movq	%r14, %rcx
	movq	%r15, %rdx
	movq	%r14, %rdi
	subq	%r11, %rdi
	subq	%r10, %rdi			/* rdi = pc - nn8 - n8 */
	movq	%rsi, %rax			/* k elements        */

	cmpq	$8, %rax
	jl	.Lv4

/* ---- 8 doubles per iteration ------------------------------------- */
	.align	16
.Lv8:
	vmovupd	(%rcx), %ymm0			/* c   */
	vmovupd	32(%rcx), %ymm5
	vaddpd	%ymm0, %ymm0, %ymm1		/* 2c  */
	vaddpd	%ymm5, %ymm5, %ymm6

	vmovupd	(%rcx,%r11), %ymm2		/* i+1 */
	vmovupd	32(%rcx,%r11), %ymm7
	vsubpd	%ymm1, %ymm2, %ymm2
	vsubpd	%ymm6, %ymm7, %ymm7
	vaddpd	(%rdi,%r10), %ymm2, %ymm2	/* + i-1 */
	vaddpd	32(%rdi,%r10), %ymm7, %ymm7

	vmovupd	(%rcx,%r10), %ymm3		/* j+1 */
	vmovupd	32(%rcx,%r10), %ymm8
	vsubpd	%ymm1, %ymm3, %ymm3
	vsubpd	%ymm6, %ymm8, %ymm8
	vaddpd	(%rdi,%r11), %ymm3, %ymm3	/* + j-1 */
	vaddpd	32(%rdi,%r11), %ymm8, %ymm8

	vmovupd	8(%rcx), %ymm4			/* k+1 */
	vmovupd	40(%rcx), %ymm10
	vsubpd	%ymm1, %ymm4, %ymm4
	vsubpd	%ymm6, %ymm10, %ymm10
	vaddpd	-8(%rcx), %ymm4, %ymm4		/* + k-1 */
	vaddpd	24(%rcx), %ymm10, %ymm10

	vmulpd	%ymm9, %ymm2, %ymm2
	vmulpd	%ymm9, %ymm7, %ymm7
	vmulpd	%ymm9, %ymm3, %ymm3
	vmulpd	%ymm9, %ymm8, %ymm8
	vmulpd	%ymm9, %ymm4, %ymm4
	vmulpd	%ymm9, %ymm10, %ymm10

	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm8, %ymm7, %ymm7
	vaddpd	%ymm4, %ymm2, %ymm2
	vaddpd	%ymm10, %ymm7, %ymm7
	vaddpd	%ymm0, %ymm2, %ymm2
	vaddpd	%ymm5, %ymm7, %ymm7

	vmovupd	%ymm2, (%rdx)
	vmovupd	%ymm7, 32(%rdx)

	addq	$64, %rcx
	addq	$64, %rdi
	addq	$64, %rdx
	subq	$8, %rax
	cmpq	$8, %rax
	jge	.Lv8

/* ---- 4 doubles --------------------------------------------------- */
.Lv4:
	cmpq	$4, %rax
	jl	.Ltail

	vmovupd	(%rcx), %ymm0
	vaddpd	%ymm0, %ymm0, %ymm1
	vmovupd	(%rcx,%r11), %ymm2
	vsubpd	%ymm1, %ymm2, %ymm2
	vaddpd	(%rdi,%r10), %ymm2, %ymm2
	vmovupd	(%rcx,%r10), %ymm3
	vsubpd	%ymm1, %ymm3, %ymm3
	vaddpd	(%rdi,%r11), %ymm3, %ymm3
	vmovupd	8(%rcx), %ymm4
	vsubpd	%ymm1, %ymm4, %ymm4
	vaddpd	-8(%rcx), %ymm4, %ymm4
	vmulpd	%ymm9, %ymm2, %ymm2
	vmulpd	%ymm9, %ymm3, %ymm3
	vmulpd	%ymm9, %ymm4, %ymm4
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm4, %ymm2, %ymm2
	vaddpd	%ymm0, %ymm2, %ymm2
	vmovupd	%ymm2, (%rdx)

	addq	$32, %rcx
	addq	$32, %rdi
	addq	$32, %rdx
	subq	$4, %rax

/* ---- scalar remainder -------------------------------------------- */
.Ltail:
	testq	%rax, %rax
	jz	.Lkdone
	.align	16
.Ls1:
	vmovsd	(%rcx), %xmm0
	vaddsd	%xmm0, %xmm0, %xmm1
	vmovsd	(%rcx,%r11), %xmm2
	vsubsd	%xmm1, %xmm2, %xmm2
	vaddsd	(%rdi,%r10), %xmm2, %xmm2
	vmovsd	(%rcx,%r10), %xmm3
	vsubsd	%xmm1, %xmm3, %xmm3
	vaddsd	(%rdi,%r11), %xmm3, %xmm3
	vmovsd	8(%rcx), %xmm4
	vsubsd	%xmm1, %xmm4, %xmm4
	vaddsd	-8(%rcx), %xmm4, %xmm4
	vmulsd	%xmm9, %xmm2, %xmm2
	vmulsd	%xmm9, %xmm3, %xmm3
	vmulsd	%xmm9, %xmm4, %xmm4
	vaddsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm4, %xmm2, %xmm2
	vaddsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx)

	addq	$8, %rcx
	addq	$8, %rdi
	addq	$8, %rdx
	decq	%rax
	jnz	.Ls1

.Lkdone:
	addq	%r10, %r14			/* next j row        */
	addq	%r10, %r15
	decq	%r13
	jnz	.Lj

	leaq	(%r14,%r10,2), %r14		/* skip 2 boundary rows */
	leaq	(%r15,%r10,2), %r15
	decq	%r12
	jnz	.Li

	xchgq	%r8, %r9			/* swap src/dst      */
	decl	%ebp
	jnz	.Lhalf

	decq	%rbx
	jnz	.Ltstep

.Lret:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	heat3d, .-heat3d

	.section	.rodata
	.align	8
.LC0:
	.double	0.125

	.section	.note.GNU-stack,"",@progbits
