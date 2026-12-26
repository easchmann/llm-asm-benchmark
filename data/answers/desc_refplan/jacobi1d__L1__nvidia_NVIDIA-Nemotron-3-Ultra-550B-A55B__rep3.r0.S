.section .rodata
.align 32
three:
	.double 3.0

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
	/* rdi = tsteps, rsi = n, rdx = A, rcx = B */
	shl	rdi, 1			/* half‑steps = 2 * tsteps */

	mov	r8, rsi
	sub	r8, 2
	and	r8, -4
	add	r8, 1			/* r8 = 1 + ((n-2) & -4)  -- first index after vector part */

	mov	r9, rsi
	dec	r9			/* r9 = n-1  -- end of interior (exclusive) */

	vbroadcastsd ymm2, [rel three]	/* ymm2 = 3.0 in all four lanes */

.half_step:
	mov	rax, 1
	cmp	rax, r8
	jge	.scalar_loop

.vector_loop:
	vmovupd	ymm0, [rdx + rax*8 - 8]	/* src[i-1 .. i+2] */
	vmovupd	ymm1, [rdx + rax*8]		/* src[i   .. i+3] */
	vaddpd	ymm0, ymm0, ymm1
	vmovupd	ymm1, [rdx + rax*8 + 8]	/* src[i+1 .. i+4] */
	vaddpd	ymm0, ymm0, ymm1
	vdivpd	ymm0, ymm0, ymm2
	vmovupd	[rcx + rax*8], ymm0		/* dst[i .. i+3] */
	add	rax, 4
	cmp	rax, r8
	jl	.vector_loop

.scalar_loop:
	cmp	rax, r9
	jge	.end_half_step
	movsd	xmm0, [rdx + rax*8 - 8]
	addsd	xmm0, [rdx + rax*8]
	addsd	xmm0, [rdx + rax*8 + 8]
	divsd	xmm0, xmm2
	movsd	[rcx + rax*8], xmm0
	inc	rax
	jmp	.scalar_loop

.end_half_step:
	/* swap src and dst */
	mov	r10, rdx
	mov	rdx, rcx
	mov	rcx, r10
	dec	rdi
	jnz	.half_step

	vzeroupper
	ret
.size jacobi1d, .-jacobi1d
