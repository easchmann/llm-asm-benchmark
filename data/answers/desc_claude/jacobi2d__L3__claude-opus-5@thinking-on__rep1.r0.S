/* jacobi2d: PolyBench-style 2-D Jacobi stencil, AVX implementation
 *
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 *   for (t = 0; t < tsteps; t++) {
 *       for (i = 1; i < n-1; i++)
 *         for (j = 1; j < n-1; j++)
 *           B[i][j] = 0.2*(A[i][j]+A[i][j-1]+A[i][j+1]+A[i+1][j]+A[i-1][j]);
 *       for (i = 1; i < n-1; i++)
 *         for (j = 1; j < n-1; j++)
 *           A[i][j] = 0.2*(B[i][j]+B[i][j-1]+B[i][j+1]+B[i+1][j]+B[i-1][j]);
 *   }
 *
 * This is implemented as 2*tsteps identical "sweeps" with the source and
 * destination pointers exchanged after every sweep.
 *
 * System V AMD64 ABI:  rdi=tsteps, rsi=n, rdx=A, rcx=B
 */

	.section .rodata
	.align 8
.LC_fifth:
	.double 0.2

	.text
	.globl	jacobi2d
	.type	jacobi2d, @function
jacobi2d:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	testq	%rdi, %rdi		/* tsteps <= 0 -> nothing to do      */
	jle	.Ldone
	cmpq	$3, %rsi		/* n < 3 -> no interior points       */
	jl	.Ldone

	movq	%rsi, %r8
	shlq	$3, %r8			/* r8  = nb   = n*8 (row stride)     */
	leaq	-2(%rsi), %r14		/* r14 = m    = n-2 (interior count) */

	movq	%r14, %r15
	andq	$-4, %r15		/* vlim = m & ~3                     */
	shlq	$3, %r15
	addq	$8, %r15		/* r15 = 8 + vlim*8  (vector end)    */
	leaq	8(,%r14,8), %rbx	/* rbx = 8 + m*8     (scalar end)    */

	vbroadcastsd .LC_fifth(%rip), %ymm15	/* ymm15 = {0.2,...}         */

	addq	%rdi, %rdi		/* rdi = 2*tsteps sweeps             */

/* ------------------------------------------------------------------ */
/* one sweep: dst[interior] = 0.2 * stencil(src)                      */
/* rdx = src, rcx = dst                                               */
/* ------------------------------------------------------------------ */
.Lsweep:
	movq	%r14, %r9		/* rows remaining = n-2              */
	leaq	(%rdx,%r8), %r10	/* cur = src + 1*nb                  */
	leaq	(%rcx,%r8), %r11	/* out = dst + 1*nb                  */

	.p2align 4
.Lrow:
	movq	%r10, %r12
	subq	%r8, %r12		/* up = cur - nb                     */
	leaq	(%r10,%r8), %r13	/* dn = cur + nb                     */

	movl	$8, %eax		/* byte offset of j = 1              */
	cmpq	%r15, %rax
	jge	.Lscalar_check

	.p2align 4
.Lvec:
	vmovupd	(%r10,%rax), %ymm0		/* center                    */
	vmovupd	-8(%r10,%rax), %ymm1		/* left                      */
	vmovupd	8(%r10,%rax), %ymm2		/* right                     */
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%r12,%rax), %ymm3		/* up                        */
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	(%r13,%rax), %ymm4		/* down                      */
	vaddpd	%ymm3, %ymm0, %ymm0
	vaddpd	%ymm4, %ymm0, %ymm0
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%r11,%rax)
	addq	$32, %rax
	cmpq	%r15, %rax
	jl	.Lvec

.Lscalar_check:
	cmpq	%rbx, %rax
	jge	.Lrow_end

	.p2align 4
.Lscalar:
	vmovsd	(%r10,%rax), %xmm0
	vaddsd	-8(%r10,%rax), %xmm0, %xmm0
	vaddsd	8(%r10,%rax), %xmm0, %xmm0
	vaddsd	(%r12,%rax), %xmm0, %xmm0
	vaddsd	(%r13,%rax), %xmm0, %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%rax)
	addq	$8, %rax
	cmpq	%rbx, %rax
	jl	.Lscalar

.Lrow_end:
	addq	%r8, %r10		/* next row                          */
	addq	%r8, %r11
	decq	%r9
	jnz	.Lrow

	xchgq	%rdx, %rcx		/* swap src and dst                  */
	decq	%rdi
	jnz	.Lsweep

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	jacobi2d, .-jacobi2d
	.section	.note.GNU-stack,"",@progbits
