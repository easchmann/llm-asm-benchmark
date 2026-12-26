/*
 * axpy —  y[i] = a * x[i] + y[i]      for i = 0 .. n-1
 *
 * void axpy(long n, double a, const double *x, double *y)
 *
 * Calling convention (System V AMD64, GNU/Linux):
 *      %rdi  = n          (long)
 *      %xmm0 = a          (double)
 *      %rsi  = x          (const double *)
 *      %rdx  = y          (double *, input and output)
 *
 *   - Uses 256-bit AVX for the main loop (no AVX-512, no FMA; the
 *     separate mul/add reproduces C's double-rounding exactly).
 *   - All registers used are caller-saved; no stack frame, no calls.
 *   - n is a runtime value; a, x, y, n may combine arbitrarily
 *     (n >= 1, x and y do not overlap).
 *   - y is peeled so stores in the vector loops are 32-byte aligned;
 *     if y is not even 8-byte aligned (not a valid double*), a fully
 *     scalar, alignment-agnostic path handles everything.
 */

	.text
	.p2align 4
	.globl	axpy
	.type	axpy, @function

axpy:
	/* Defensive no-op for n <= 0 (the contract guarantees n >= 1). */
	testq		%rdi, %rdi
	jle		.Ldone

	/*
	 * Broadcast the scale factor.  %xmm0 keeps the scalar value of a
	 * for the scalar stages; %ymm1 becomes { a, a, a, a }.
	 */
	vmovddup	%xmm0, %xmm1			/* VEX.128: %ymm1 = {a, a, 0, 0}            */
	vperm2f128	$0x00, %ymm1, %ymm1, %ymm1	/* duplicate lane 0: %ymm1 = {a,a,a,a}      */

	/* A valid double* is 8-byte aligned.  If it is not (never happens
	 * for well-formed input), take the fully scalar path below.      */
	testb		$7, %dl
	jne		.Lscalar_all

	/*
	 * Scalar peel: consume the 1..3 elements that separate y from the
	 * next 32-byte boundary so the vector loops can use aligned
	 * 32-byte stores.  (y mod 32 is a multiple of 8 here.)
	 */
	movq		%rdx, %rax
	andl		$31, %eax		/* %rax = y mod 32                  */
	je		.Laligned		/* y already 32-byte aligned        */
	movl		$32, %ecx
	subl		%eax, %ecx		/* bytes to the next boundary       */
	shrl		$3, %ecx		/* ... as an element count (1..3)   */
	cmpq		%rdi, %rcx
	cmova		%rdi, %rcx		/* k = min(k, n)                    */
	subq		%rcx, %rdi		/* n -= k                           */
.Lpeel:
	vmovsd		(%rsi), %xmm2
	vmulsd		%xmm0, %xmm2, %xmm2	/* a * x                            */
	vaddsd		(%rdx), %xmm2, %xmm2	/* a * x + y                        */
	vmovsd		%xmm2, (%rdx)
	addq		$8, %rsi
	addq		$8, %rdx
	decq		%rcx
	jne		.Lpeel

.Laligned:
	/*
	 * Main loop: 8 doubles per iteration (two independent 256-bit
	 * chains).  y is 32-byte aligned at the loop top (peeled above,
	 * advanced by 64 bytes per iteration), so the stores may be
	 * aligned moves.  x is read with unaligned loads (no assumption).
	 */
	cmpq		$8, %rdi
	jb		.Lrem4
	.p2align 5
.Lmain:
	vmovupd		(%rsi), %ymm2
	vmovupd		32(%rsi), %ymm3
	vmulpd		%ymm1, %ymm2, %ymm2	/* a * x          */
	vmulpd		%ymm1, %ymm3, %ymm3
	vmovupd		(%rdx), %ymm4
	vmovupd		32(%rdx), %ymm5
	vaddpd		%ymm2, %ymm4, %ymm4	/* a * x + y      */
	vaddpd		%ymm3, %ymm5, %ymm5
	vmovapd		%ymm4, (%rdx)
	vmovapd		%ymm5, 32(%rdx)
	addq		$64, %rsi
	addq		$64, %rdx
	subq		$8, %rdi
	cmpq		$8, %rdi
	jae		.Lmain

	/*
	 * Handle 4 more at a time while 4 remain.  y is still 32-byte
	 * aligned (every step so far advanced it by multiples of 32).
	 */
.Lrem4:
	cmpq		$4, %rdi
	jb		.Ltail
	vmovupd		(%rsi), %ymm2
	vmulpd		%ymm1, %ymm2, %ymm2	/* a * x          */
	vmovupd		(%rdx), %ymm3
	vaddpd		%ymm2, %ymm3, %ymm3	/* a * x + y      */
	vmovapd		%ymm3, (%rdx)
	addq		$32, %rsi
	addq		$32, %rdx
	subq		$4, %rdi
	cmpq		$4, %rdi
	jae		.Lrem4
	/* fall through: 1..3 elements left */

.Lscalar_all:	/* entered directly from the top when y has odd alignment */
.Ltail:		/* scalar cleanup: no alignment assumptions at all        */
	testq		%rdi, %rdi
	je		.Ldone
	vmovsd		(%rsi), %xmm2
	vmulsd		%xmm0, %xmm2, %xmm2	/* a * x          */
	vaddsd		(%rdx), %xmm2, %xmm2	/* a * x + y      */
	vmovsd		%xmm2, (%rdx)
	addq		$8, %rsi
	addq		$8, %rdx
	decq		%rdi
	jne		.Ltail

.Ldone:
	vzeroupper
	ret

	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
