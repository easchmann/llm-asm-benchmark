.section .rodata
.align 32
three:
	.double 3.0, 3.0, 3.0, 3.0

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
	/* rdi = tsteps, rsi = n, rdx = A, rcx = B */
	shl	$1, %rdi			/* half‑steps = 2 * tsteps */

	mov	%rsi, %r8
	sub	$2, %r8
	and	$-4, %r8
	add	$1, %r8			/* r8 = 1 + ((n-2) & -4)  -- first index after vector part */

	mov	%rsi, %r9
	dec	%r9			/* r9 = n-1  -- end of interior (exclusive) */

	vbroadcastsd three(%rip), %ymm2	/* ymm2 = 3.0 in all four lanes */

.half_step:
	mov	$1, %rax
	cmp	%r8, %rax
	jge	.scalar_loop

.vector_loop:
	vmovupd	(%rdx,%rax,8), %ymm1		/* src[i .. i+3] */
	vmovupd	-8(%rdx,%rax,8), %ymm0		/* src[i-1 .. i+2] */
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	8(%rdx,%rax,8), %ymm1		/* src[i+1 .. i+4] */
	vaddpd	%ymm1, %ymm0, %ymm0
	vdivpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%rcx,%rax,8)		/* dst[i .. i+3] */
	add	$4, %rax
	cmp	%r8, %rax
	jl	.vector_loop

.scalar_loop:
	cmp	%r9, %rax
	jge	.end_half_step
	movsd	-8(%rdx,%rax,8), %xmm0
	addsd	(%rdx,%rax,8), %xmm0
	addsd	8(%rdx,%rax,8), %xmm0
	divsd	%xmm2, %xmm0
	movsd	%xmm0, (%rcx,%rax,8)
	inc	%rax
	jmp	.scalar_loop

.end_half_step:
	/* swap src and dst */
	mov	%rdx, %r10
	mov	%rcx, %rdx
	mov	%r10, %rcx
	dec	%rdi
	jnz	.half_step

	vzeroupper
	ret
.size jacobi1d, .-jacobi1d
