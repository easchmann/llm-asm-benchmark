/*
 * scal(long n, double a, double *x)
 *
 *   System V AMD64 ABI:  rdi = n, xmm0 = a, rsi = x
 *   No calls, no stack use, only caller-saved registers.
 *   Uses SSE2-compatible scalar code (vmulsd) and AVX/AVX2 packed code
 *   (vbroadcastsd ymm,xmm -> AVX2; vmulpd/vmovapd -> AVX).
 */

	.file	"scal.S"
	.text
	.globl	scal
	.type	scal, @function
	.p2align 4
scal:
	/* ymm0 = [a a a a]  (kept invariant: never a destination) */
	vbroadcastsd	%xmm0, %ymm0

	movq	%rdi, %rcx		/* rcx = n */
	cmpq	$4, %rcx
	jb	.Ltail			/* n <= 3: plain scalar loop */

	/*
	 * Prologue: scalar work until x is 32-byte aligned, so the
	 * vector body can use aligned loads/stores.  skip is 0..3.
	 */
	movq	%rsi, %rax
	negq	%rax
	andq	$31, %rax		/* bytes to next 32B boundary    */
	shrq	$3, %rax		/* rax = elements to skip (0..3)  */
	testq	%rax, %rax
	je	.Laligned
	movq	%rax, %rdx
.Lskip:
	vmulsd	%xmm0, (%rsi), %xmm1
	vmovsd	%xmm1, (%rsi)
	addq	$8, %rsi
	decq	%rdx
	jnz	.Lskip
	subq	%rax, %rcx		/* rcx = remaining, >= 1 */

.Laligned:
	/* x is 32-byte aligned here, rcx >= 1 */
	movq	%rcx, %rdx
	shrq	$3, %rdx		/* number of 8-element blocks */
	je	.Lchk4
	.p2align 4
.Lloop8:
	prefetcht0	256(%rsi)	/* stream ahead for large n */
	vmovapd	(%rsi), %ymm1
	vmovapd	32(%rsi), %ymm2
	vmulpd	%ymm0, %ymm1, %ymm1
	vmulpd	%ymm0, %ymm2, %ymm2
	vmovapd	%ymm1, (%rsi)
	vmovapd	%ymm2, 32(%rsi)
	addq	$64, %rsi
	decq	%rdx
	jnz	.Lloop8

.Lchk4:
	andq	$7, %rcx		/* rcx = leftover (0..7) */
	cmpq	$4, %rcx
	jb	.Ltail
	vmovapd	(%rsi), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovapd	%ymm1, (%rsi)
	addq	$32, %rsi
	subq	$4, %rcx		/* rcx = 0..3 */

	/* scalar tail: rcx elements left at rsi */
.Ltail:
	testq	%rcx, %rcx
	je	.Ldone
	.p2align 4
.Lsloop:
	vmulsd	%xmm0, (%rsi), %xmm1
	vmovsd	%xmm1, (%rsi)
	addq	$8, %rsi
	decq	%rcx
	jnz	.Lsloop

.Ldone:
	vzeroupper			/* avoid AVX->SSE penalty for caller */
	ret
	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
