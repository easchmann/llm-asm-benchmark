/* jacobi1d.S -- x86-64 AVX implementation of the 1D Jacobi sweep.
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * The work is done as 2*tsteps "half-steps": each half-step reads the whole
 * interior of the source array (rdx) and writes the interior of the first
 * array (rcx); the two pointers are swapped afterwards, so half-step 0 goes
 * A -> B, half-step 1 goes B -> A, etc.  After 2*tsteps half-steps the
 * pointers are back to the original B and A roles.  Only indices 1 .. n-2 are
 * ever written, so the boundary values are preserved.
 */

	.file	"jacobi1d.S"
	.text
	.globl	jacobi1d
	.type	jacobi1d, @function
	.p2align 4
jacobi1d:
	/* rdi = tsteps, rsi = n, rdx = A (source), rcx = B (destination) */
	testq	%rdi, %rdi
	jle	.Lexit

	addq	%rdi, %rdi		/* rdi = 2*tsteps half-steps left */

	leaq	-1(%rsi), %r9		/* r9 = n-1 : exclusive end of the interior */
	leaq	-2(%rsi), %rax
	andq	$-4, %rax
	leaq	1(%rax), %r8		/* r8 = 1 + 4*floor((n-2)/4) : end of vector part */

	vbroadcastsd	.LC0(%rip), %ymm2	/* 3.0 in all four lanes */

	.p2align 4
.Lhalf:
	movl	$1, %eax		/* i = 1 */
	cmpq	%r8, %rax
	jae	.Lscalar

	.p2align 4
.Lvec:
	vmovupd	-8(%rdx,%rax,8), %ymm0		/* src[i-1 .. i+2] */
	vaddpd	(%rdx,%rax,8), %ymm0, %ymm0	/* + src[i .. i+3]   */
	vaddpd	8(%rdx,%rax,8), %ymm0, %ymm0	/* + src[i+1 .. i+4] */
	vdivpd	%ymm2, %ymm0, %ymm0		/* / 3.0             */
	vmovupd	%ymm0, (%rcx,%rax,8)		/* dst[i .. i+3]     */
	addq	$4, %rax
	cmpq	%r8, %rax
	jb	.Lvec

	/* at most (n-2) % 4 == 0..3 elements remain */
.Lscalar:
	cmpq	%r9, %rax
	jae	.Lswap
	.p2align 4
.Lsclr:
	vmovsd	-8(%rdx,%rax,8), %xmm0		/* src[i-1] */
	vaddsd	(%rdx,%rax,8), %xmm0, %xmm0	/* + src[i]  */
	vaddsd	8(%rdx,%rax,8), %xmm0, %xmm0	/* + src[i+1] */
	vdivsd	%xmm2, %xmm0, %xmm0		/* / 3.0 (lane 0 of ymm2) */
	vmovsd	%xmm0, (%rcx,%rax,8)		/* dst[i] */
	addq	$1, %rax
	cmpq	%r9, %rax
	jb	.Lsclr

.Lswap:
	movq	%rdx, %r10
	movq	%rcx, %rdx
	movq	%r10, %rcx
	decq	%rdi
	jnz	.Lhalf

.Lexit:
	vzeroupper
	ret

	.size	jacobi1d, .-jacobi1d

	.section	.rodata
	.align	32
.LC0:
	.double	3.0
	.double	3.0
	.double	3.0
	.double	3.0

	.section	.note.GNU-stack,"",@progbits
