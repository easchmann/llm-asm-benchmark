/* scal: multiply each of the n doubles in x by a, in place.
   void scal(long n, double a, double *x)
   System V AMD64: n in rdi, a in xmm0, x in rsi.
   Uses AVX (256-bit) for the bulk, VEX scalar for the tail.
   Clobbers only caller-saved registers; no stack, no calls. */

	.text
	.globl	scal
	.type	scal, @function
scal:
	movq	%rdi, %rax
	andq	$-4, %rax		/* rax = n & -4: end of the vector part */
	vbroadcastsd %xmm0, %ymm0	/* ymm0 = [a, a, a, a] */
	xorl	%ecx, %ecx		/* rcx = i = 0 */

	/* Vector loop: four doubles per iteration, unaligned access. */
.Lvec_loop:
	cmpq	%rax, %rcx
	jge	.Lscalar_loop
	vmovupd	(%rsi,%rcx,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rsi,%rcx,8)
	addq	$4, %rcx
	jmp	.Lvec_loop

	/* Scalar loop: handles the remaining 0..3 elements (i < n). */
.Lscalar_loop:
	cmpq	%rdi, %rcx
	jge	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi,%rcx,8)
	addq	$1, %rcx
	jmp	.Lscalar_loop

.Ldone:
	vzeroupper
	ret
	.size	scal, .-scal
