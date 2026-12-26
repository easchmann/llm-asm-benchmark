/* axpy.S: y = a*x + y for double precision vectors */
/* System V AMD64 ABI: n in rdi, a in xmm0, x in rsi, y in rdx */

	.section .text
	.balign 16
	.globl axpy
	.type axpy, @function
axpy:
	/* rax = n rounded down to multiple of 4 */
	mov	%rdi, %rax
	and	$-4, %rax		/* rax = n & -4 */

	/* rcx = element index i */
	xor	%rcx, %rcx

	/* Broadcast scalar a (in xmm0) to all 4 lanes of ymm0 */
	vbroadcastsd	%xmm0, %ymm0

	/* ---- Vector loop: 4 doubles per iteration (AVX 256-bit) ---- */
	.balign 16
.Lvec_loop:
	cmp	%rax, %rcx
	jge	.Lscalar_loop

	/* Load x[i..i+3] (unaligned) */
	vmovupd	(%rsi,%rcx,8), %ymm1
	/* ymm1 = x * a */
	vmulpd	%ymm0, %ymm1, %ymm1
	/* Load y[i..i+3] */
	vmovupd	(%rdx,%rcx,8), %ymm2
	/* ymm1 = x*a + y */
	vaddpd	%ymm2, %ymm1, %ymm1
	/* Store result to y[i..i+3] */
	vmovupd	%ymm1, (%rdx,%rcx,8)

	add	$4, %rcx
	jmp	.Lvec_loop

	/* ---- Scalar loop: handle remaining 0..3 elements ---- */
	.balign 16
.Lscalar_loop:
	cmp	%rdi, %rcx
	jge	.Ldone

	/* Load x[i] */
	vmovsd	(%rsi,%rcx,8), %xmm1
	/* xmm1 = x[i] * a (xmm0 still holds a in low lane) */
	vmulsd	%xmm0, %xmm1, %xmm1
	/* Load y[i] */
	vmovsd	(%rdx,%rcx,8), %xmm2
	/* xmm1 += y[i] */
	vaddsd	%xmm2, %xmm1, %xmm1
	/* Store y[i] */
	vmovsd	%xmm1, (%rdx,%rcx,8)

	inc	%rcx
	jmp	.Lscalar_loop

.Ldone:
	/* Clean up upper YMM state for legacy SSE callers */
	vzeroupper
	ret

	.size axpy, .-axpy
