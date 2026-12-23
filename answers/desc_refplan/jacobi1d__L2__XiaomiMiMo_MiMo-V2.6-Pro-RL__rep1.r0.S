	.file	"jacobi1d.S"

/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * Each "step" is two half-steps:
 *   half-step 1:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for 1 <= i <= n-2
 *   half-step 2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for 1 <= i <= n-2
 *
 * The two half-steps are handled by the same code: rdx is the source
 * array, rcx the destination array, and the two are swapped after every
 * half-step, so after 2*tsteps half-steps they are back in place.
 *
 * Registers:
 *   rdi = 2 * tsteps (number of half-steps)
 *   rsi = n
 *   rdx = source pointer (A), rcx = destination pointer (B)  [swapped]
 *   rax = interior index i
 *   r8  = 1 + ((n-2) & -4)   end of the vectorized part
 *   r9  = n - 1              exclusive end of the interior
 *   ymm2 = [3.0, 3.0, 3.0, 3.0]
 *
 * System V ABI: only caller-saved registers are used and no calls are
 * made, so nothing needs to be saved on the stack.
 */

	.text
	.p2align 4
	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	vbroadcastsd	.LC0(%rip), %ymm2		/* ymm2 = 3.0 in all lanes */

	lea	(%rdi,%rdi), %rdi			/* rdi = 2 * tsteps */
	lea	-2(%rsi), %r8
	and	$-4, %r8
	inc	%r8					/* r8 = 1 + ((n-2) & -4) */
	lea	-1(%rsi), %r9				/* r9 = n - 1 */

/*
 * One half-step.  Interior range: 1 .. n-2 (inclusive).
 */
	.p2align 4
.Lhalfstep:
	mov	$1, %eax				/* i = 1 */
	cmp	%rax, %r8
	jle	.Lscalar				/* fewer than 4 interior elements */

	.p2align 4
.Lvector:
	/* four results at once: rax .. rax+3  (all <= n-2) */
	vmovupd	-8(%rdx,%rax,8), %ymm0			/* src[i-1 .. i+2] */
	vaddpd	(%rdx,%rax,8), %ymm0, %ymm0		/* + src[i .. i+3] */
	vaddpd	8(%rdx,%rax,8), %ymm0, %ymm0		/* + src[i+1 .. i+4] */
	vdivpd	%ymm2, %ymm0, %ymm0			/* / 3.0 */
	vmovupd	%ymm0, (%rcx,%rax,8)			/* dst[i .. i+3] */
	add	$4, %rax
	cmp	%rax, %r8
	jg	.Lvector

.Lscalar:
	cmp	%rax, %r9
	jle	.Lnext

	.p2align 4
.Lscloop:
	vmovsd	-8(%rdx,%rax,8), %xmm0			/* src[i-1] */
	vaddsd	(%rdx,%rax,8), %xmm0, %xmm0		/* + src[i] */
	vaddsd	8(%rdx,%rax,8), %xmm0, %xmm0		/* + src[i+1] */
	vdivsd	%xmm2, %xmm0, %xmm0			/* / 3.0  (lane 0 = 3.0) */
	vmovsd	%xmm0, (%rcx,%rax,8)			/* dst[i] */
	inc	%rax
	cmp	%rax, %r9
	jg	.Lscloop

.Lnext:
	/* swap source and destination for the next half-step */
	mov	%rdx, %r10
	mov	%rcx, %rdx
	mov	%r10, %rcx

	dec	%rdi
	jnz	.Lhalfstep

	vzeroupper
	ret
	.size	jacobi1d, .-jacobi1d

	.section	.rodata
	.align	8
.LC0:
	.double	3.0

	.section	.note.GNU-stack,"",@progbits
