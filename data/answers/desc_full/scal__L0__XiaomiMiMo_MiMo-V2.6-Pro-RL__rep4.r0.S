/*
 * void scal(long n, double a, double *x);
 *
 * x[i] = a * x[i]  for i = 0 .. n-1       (in place)
 *
 * System V AMD64: rdi = n, xmm0 = a, rsi = x
 * Gnu assembler, AT&T syntax.  Uses AVX/AVX2 (256-bit vectors).
 */

	.file	"scal.S"
	.text
	.p2align 4
	.globl	scal
	.type	scal, @function
scal:
	testq	%rdi, %rdi		# nothing to do for n <= 0
	jle	.Ldone

	# rdi = n, xmm0 = a, rsi = x
	vbroadcastsd	%xmm0, %ymm0	# ymm0 = [a a a a]; low lane still holds a

	movq	%rdi, %rcx
	shrq	$3, %rcx		# rcx = number of complete 8-wide chunks
	movq	%rdi, %rdx
	andq	$7, %rdx		# rdx = scalar tail count (n & 7)

	testq	%rcx, %rcx
	jz	.Lscalar		# n < 8: go straight to the scalar loop

	# --- main loop: 4 x 8 = 32 doubles per iteration ---
.Lv4:
	cmpq	$4, %rcx
	jb	.Lv1

	vmovupd	(%rsi),   %ymm1
	vmovupd	32(%rsi), %ymm2
	vmovupd	64(%rsi), %ymm3
	vmovupd	96(%rsi), %ymm4

	vmulpd	%ymm0, %ymm1, %ymm1
	vmulpd	%ymm0, %ymm2, %ymm2
	vmulpd	%ymm0, %ymm3, %ymm3
	vmulpd	%ymm0, %ymm4, %ymm4

	vmovupd	%ymm1, (%rsi)
	vmovupd	%ymm2, 32(%rsi)
	vmovupd	%ymm3, 64(%rsi)
	vmovupd	%ymm4, 96(%rsi)

	addq	$128, %rsi
	subq	$4, %rcx
	jmp	.Lv4

	# --- leftover 8-wide chunks ---
.Lv1:
	testq	%rcx, %rcx
	jz	.Lscalar

	vmovupd	(%rsi), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rsi)

	addq	$32, %rsi
	decq	%rcx
	jmp	.Lv1

	# --- scalar tail: n & 7 elements ---
.Lscalar:
	testq	%rdx, %rdx
	jz	.Ldone
.Lsloop:
	vmulsd	(%rsi), %xmm0, %xmm1	# xmm0[63:0] still holds a
	vmovsd	%xmm1, (%rsi)
	addq	$8, %rsi
	decq	%rdx
	jne	.Lsloop

.Ldone:
	vzeroupper			# avoid AVX->SSE transition penalties
	ret

	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
