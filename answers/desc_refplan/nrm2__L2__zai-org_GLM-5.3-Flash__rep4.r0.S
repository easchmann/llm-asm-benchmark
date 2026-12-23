	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	/* rdi = n, rsi = x */
	mov		rax, rdi
	and		rax, -4			/* rax = n & -4 (largest multiple of 4 <= n) */
	xor		ecx, ecx		/* i = 0 */
	vxorpd	ymm0, ymm0, ymm0	/* vector accumulator of squares = 0 */

	/* Vector loop: process 4 doubles per iteration */
.Lvec:
	cmp		rcx, rax
	jae		.Lreduce
	vmovupd	ymm1, [rsi + rcx*8]
	vmulpd	ymm1, ymm1, ymm1
	vaddpd	ymm0, ymm0, ymm1
	add		rcx, 4
	jmp		.Lvec

	/* Reduce the four accumulator lanes into the low lane of xmm0 */
.Lreduce:
	cmp		rax, 0
	je		.Lscalar_setup
	vextractf128	xmm1, ymm0, 1
	vaddpd	xmm0, xmm0, xmm1
	movhlps	xmm1, xmm0
	addsd	xmm0, xmm1
	vzeroupper

	/* Scalar tail: i from rax to n-1 */
.Lscalar_setup:
	mov		rcx, rax
.Lscalar:
	cmp		rcx, rdi
	jae		.Ldone
	vaddsd	xmm0, xmm0, [rsi + rcx*8]
	inc		rcx
	jmp		.Lscalar

.Ldone:
	vsqrtsd	xmm0, xmm0, xmm0
	vzeroupper
	ret
	.size	nrm2, .-nrm2
