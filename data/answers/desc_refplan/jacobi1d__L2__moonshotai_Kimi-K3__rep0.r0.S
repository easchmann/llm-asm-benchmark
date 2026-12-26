	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

/* void jacobi1d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Each time step is two identical half-steps (src -> dst), with the
 * pointers swapped between them.  rdi is turned into the number of
 * half-steps, 2*tsteps, so the two loops of the C code become one.
 *   r8 = 1 + ((n-2) & -4)   end index of the 4-wide vector part
 *   r9 = n - 1              end index of the interior (exclusive)
 *   ymm2 = 3.0 in all four lanes
 * Only caller-saved registers are used.
 */
jacobi1d:
	addq	%rdi, %rdi		/* half-steps = 2 * tsteps */

	leaq	-2(%rsi), %rax		/* n - 2 = number of interior points */
	andq	$-4, %rax
	leaq	1(%rax), %r8		/* vector bound: 1 + ((n-2) & -4) */
	leaq	-1(%rsi), %r9		/* interior end: n - 1 */

	vbroadcastsd	.LC3(%rip), %ymm2	/* 3.0 in every lane */

	movq	$1, %rax		/* i = 1 */
.Lhalfstep:
	cmpq	%r8, %rax
	jge	.Lscalar_entry		/* fewer than 4 interior points left */
.Lvec_loop:				/* dst[i..i+3] = (src[i-1..i+2] + src[i..i+3] + src[i+1..i+4]) / 3 */
	vmovupd	-8(%rdx,%rax,8), %ymm0
	vaddpd	(%rdx,%rax,8), %ymm0, %ymm0
	vaddpd	8(%rdx,%rax,8), %ymm0, %ymm0
	vdivpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	cmpq	%r8, %rax
	jl	.Lvec_loop
.Lscalar_entry:
	cmpq	%r9, %rax
	jge	.Lswap			/* interior finished */
.Lscalar_loop:				/* dst[i] = (src[i-1] + src[i] + src[i+1]) / 3 */
	vmovsd	-8(%rdx,%rax,8), %xmm0
	vaddsd	(%rdx,%rax,8), %xmm0, %xmm0
	vaddsd	8(%rdx,%rax,8), %xmm0, %xmm0
	vdivsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx,%rax,8)
	addq	$1, %rax
	cmpq	%r9, %rax
	jl	.Lscalar_loop
.Lswap:
	xchgq	%rdx, %rcx		/* dst of this half-step becomes src of the next */
	movq	$1, %rax		/* i = 1 */
	subq	$1, %rdi
	jne	.Lhalfstep

	vzeroupper
	ret
	.size	jacobi1d, .-jacobi1d

	.section	.rodata
	.p2align	3
.LC3:
	.double	3.0
