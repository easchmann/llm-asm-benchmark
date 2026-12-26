/* axpy: y = a*x + y  for arrays of n doubles
 *
 * void axpy(long n, double a, const double *x, double *y);
 *
 * SysV AMD64 ABI:
 *   %rdi = n       (long,  >= 1)
 *   %xmm0 = a      (double)
 *   %rsi = x       (const double *)
 *   %rdx = y       (double *)       input + output
 *
 * Strategy:
 *   - broadcast a into ymm0
 *   - main loop: 4 doubles / iteration using 256-bit FPU ops (AVX/AVX2)
 *   - tail: 2 doubles at a time with 128-bit ops (SSE2)
 *   - last element (if any) with a scalar 64-bit operation
 *
 * All memory accesses use unaligned forms (vmovupd / vmovsd), so no
 * assumption about pointer alignment is made. x and y never overlap, so
 * the loads and stores may be freely interleaved.
 */

	.text
	.globl	axpy
	.type	axpy, @function
axpy:
	vbroadcastsd	%xmm0, %ymm0		# ymm0 = [a a a a]

	movq	%rdi, %rcx			# rcx = n

	/* ---- main loop: 4 doubles per iteration ---- */
	movq	%rcx, %rax
	shrq	$2, %rax			# rax = n / 4
	jz	.Ltail				# n < 4 -> only tail work

	.p2align 4,,15
.Lloop4:
	vmovupd	(%rsi), %ymm1			# ymm1 = x[i .. i+3]
	vmovupd	(%rdx), %ymm2			# ymm2 = y[i .. i+3]
	vmulpd	%ymm0, %ymm1, %ymm1		# ymm1 = a * x[i .. i+3]
	vaddpd	%ymm2, %ymm1, %ymm1		# ymm1 = y[i .. i+3] + a*x[...]
	vmovupd	%ymm1, (%rdx)			# y[i .. i+3] = ymm1
	addq	$32, %rsi
	addq	$32, %rdx
	decq	%rax
	jnz	.Lloop4

.Ltail:
	andq	$3, %rcx			# rcx = n % 4
	jz	.Ldone

	/* ---- tail: 2 doubles at a time (128-bit) ---- */
	.p2align 4,,15
.Lloop2:
	cmpq	$2, %rcx
	jb	.Lloop1
	vmovupd	(%rsi), %xmm1			# xmm1 = [x[i] x[i+1]]
	vmovupd	(%rdx), %xmm2			# xmm2 = [y[i] y[i+1]]
	vmulpd	%xmm0, %xmm1, %xmm1		# low half of ymm0 is [a a]
	vaddpd	%xmm2, %xmm1, %xmm1
	vmovupd	%xmm1, (%rdx)
	addq	$16, %rsi
	addq	$16, %rdx
	subq	$2, %rcx
	jmp	.Lloop2

	/* ---- final element(s): scalar ---- */
	.p2align 4,,15
.Lloop1:
	testq	%rcx, %rcx
	jz	.Ldone

.Lone:
	vmovsd	(%rsi), %xmm1
	vmovsd	(%rdx), %xmm2
	vmulsd	%xmm0, %xmm1, %xmm1		# scalar a is in xmm0[0]
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rcx
	jnz	.Lone

.Ldone:
	vzeroupper				# avoid AVX->SSE transition penalty
	ret

	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
