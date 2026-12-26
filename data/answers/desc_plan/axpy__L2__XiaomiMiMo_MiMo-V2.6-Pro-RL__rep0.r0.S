/* axpy(n, a, x, y): y[i] += a * x[i], i = 0 .. n-1
 * n -> rdi, a -> xmm0, x -> rsi, y -> rdx  (System V AMD64)
 * x and y do not overlap; n >= 1.
 */
	.text
	.globl	axpy
	.type	axpy, @function
axpy:
	/* Defensive guard: if n <= 0, do nothing. */
	testq	%rdi, %rdi
	jle	.Ldone

	/* Counters: rcx = number of 4-double blocks, r10 = remaining elements. */
	movq	%rdi, %rcx
	shrq	$2, %rcx
	movq	%rdi, %r10
	andq	$3, %r10

	/* Running pointers. */
	movq	%rsi, %r8
	movq	%rdx, %r9

	/* Broadcast scalar a into all 4 lanes of ymm0.
	 * (The low 64 bits still contain a for the scalar tail.) */
	vbroadcastsd	%xmm0, %ymm0

	testq	%rcx, %rcx
	jz	.Ltail

	.p2align 4
.Lvloop:
	vmovupd	(%r8), %ymm1		/* load  x[4k .. 4k+3] */
	vmovupd	(%r9), %ymm2		/* load  y[4k .. 4k+3] */
	vmulpd	%ymm0, %ymm1, %ymm1	/* a * x              */
	vaddpd	%ymm1, %ymm2, %ymm2	/* a*x + y            */
	vmovupd	%ymm2, (%r9)		/* store y            */
	addq	$32, %r8
	addq	$32, %r9
	decq	%rcx
	jnz	.Lvloop
	/* here r8 = x + (n & ~3), r9 = y + (n & ~3) */

.Ltail:
	testq	%r10, %r10
	jz	.Ldone

	.p2align 4
.Lsloop:
	movsd	(%r8), %xmm1
	mulsd	%xmm0, %xmm1		/* a * x[i]           */
	addsd	(%r9), %xmm1		/* a*x[i] + y[i]      */
	movsd	%xmm1, (%r9)
	addq	$8, %r8
	addq	$8, %r9
	decq	%r10
	jnz	.Lsloop

.Ldone:
	vzeroupper
	ret

	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
