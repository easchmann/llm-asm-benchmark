/* void axpy(long n, double a, const double *x, double *y)
 *
 * System V AMD64 calling convention:
 *   rdi  = n
 *   xmm0 = a
 *   rsi  = x
 *   rdx  = y
 *
 * Computes: y[i] = a * x[i] + y[i]  for i in [0, n)
 *
 * Strategy:
 *   - Broadcast a into all 4 lanes of ymm0.
 *   - Vector loop: 4 doubles (32 bytes) per iteration using 256-bit
 *     AVX unaligned loads/stores, separate multiply and add (no FMA,
 *     to keep the same rounding as the C code).
 *   - Scalar remainder loop: handles the final n % 4 elements with
 *     VEX-encoded scalar ops (avoids legacy SSE while YMM state is dirty).
 *   - vzeroupper before ret.
 *   - Only caller-saved registers are used; no stack frame, no calls.
 */

	.text
	.globl	axpy
	.type	axpy, @function
axpy:
	/* ymm0 = {a, a, a, a}; xmm0 low lane still holds the scalar a
	 * (register-source vbroadcastsd is AVX2, which is permitted). */
	vbroadcastsd	%xmm0, %ymm0

	/* r8 = nv = n rounded down to a multiple of 4 (n & -4). */
	movq	%rdi, %r8
	andq	$-4, %r8

	/* rcx = i = 0 (32-bit xor zero-extends into rcx). */
	xorl	%ecx, %ecx

	/* ---- Vector loop: indices [0, nv), 4 elements per iteration ---- */
.Lvector_loop:
	cmpq	%r8, %rcx
	jae	.Lscalar_loop		/* while (i < nv) */
	vmovupd	(%rsi,%rcx,8), %ymm1	/* ymm1 = x[i..i+3] */
	vmulpd	%ymm0, %ymm1, %ymm1	/* ymm1 = a * x[i..i+3] */
	vaddpd	(%rdx,%rcx,8), %ymm1, %ymm1 /* ymm1 += y[i..i+3] (unaligned mem op is legal for VEX) */
	vmovupd	%ymm1, (%rdx,%rcx,8)	/* y[i..i+3] = a*x[i..i+3] + y[i..i+3] */
	addq	$4, %rcx
	jmp	.Lvector_loop

	/* ---- Scalar remainder loop: indices [nv, n) ---- */
.Lscalar_loop:
	cmpq	%rdi, %rcx
	jae	.Ldone			/* while (i < n) */
	vmovsd	(%rsi,%rcx,8), %xmm1	/* xmm1 = x[i] */
	vmulsd	%xmm0, %xmm1, %xmm1	/* xmm1 = a * x[i] */
	vaddsd	(%rdx,%rcx,8), %xmm1, %xmm1 /* xmm1 += y[i] */
	vmovsd	%xmm1, (%rdx,%rcx,8)	/* y[i] = a*x[i] + y[i] */
	incq	%rcx
	jmp	.Lscalar_loop

.Ldone:
	vzeroupper			/* clear dirty upper YMM state */
	ret
	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
