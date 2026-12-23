	.text
	.p2align 4
	.globl axpy
	.type axpy, @function

/* void axpy(long n, double a, const double *x, double *y)
 *
 * Arguments:
 *   rdi  = n
 *   xmm0 = a
 *   rsi  = x
 *   rdx  = y
 */
axpy:
	/* Broadcast a into all four lanes of ymm0. */
	vbroadcastsd	%xmm0, %ymm0

	xorl		%ecx, %ecx		/* i = 0 */

	/* Number of elements handled by the 16-wide main loop. */
	movq		%rdi, %r8
	andq		$-16, %r8
	testq		%r8, %r8
	je		.Lvector4_setup

	.p2align 4
.Lloop16:
	vmovupd		(%rsi,%rcx,8), %ymm1
	vmovupd		32(%rsi,%rcx,8), %ymm3
	vmovupd		64(%rsi,%rcx,8), %ymm5
	vmovupd		96(%rsi,%rcx,8), %ymm7

	vmulpd		%ymm0, %ymm1, %ymm1
	vmulpd		%ymm0, %ymm3, %ymm3
	vmulpd		%ymm0, %ymm5, %ymm5
	vmulpd		%ymm0, %ymm7, %ymm7

	vaddpd		(%rdx,%rcx,8), %ymm1, %ymm1
	vaddpd		32(%rdx,%rcx,8), %ymm3, %ymm3
	vaddpd		64(%rdx,%rcx,8), %ymm5, %ymm5
	vaddpd		96(%rdx,%rcx,8), %ymm7, %ymm7

	vmovupd		%ymm1, (%rdx,%rcx,8)
	vmovupd		%ymm3, 32(%rdx,%rcx,8)
	vmovupd		%ymm5, 64(%rdx,%rcx,8)
	vmovupd		%ymm7, 96(%rdx,%rcx,8)

	addq		$16, %rcx
	cmpq		%r8, %rcx
	jb		.Lloop16

.Lvector4_setup:
	/* Finish any remaining complete groups of four elements. */
	movq		%rdi, %r8
	andq		$-4, %r8
	cmpq		%r8, %rcx
	jae		.Lscalar_tail

	.p2align 4
.Lvector4:
	vmovupd		(%rsi,%rcx,8), %ymm1
	vmulpd		%ymm0, %ymm1, %ymm1
	vaddpd		(%rdx,%rcx,8), %ymm1, %ymm1
	vmovupd		%ymm1, (%rdx,%rcx,8)

	addq		$4, %rcx
	cmpq		%r8, %rcx
	jb		.Lvector4

	.p2align 4
.Lscalar_tail:
	cmpq		%rdi, %rcx
	jae		.Ldone

	vmovsd		(%rsi,%rcx,8), %xmm1
	vmulsd		%xmm0, %xmm1, %xmm1
	vmovsd		(%rdx,%rcx,8), %xmm2
	vaddsd		%xmm2, %xmm1, %xmm1
	vmovsd		%xmm1, (%rdx,%rcx,8)

	incq		%rcx
	jmp		.Lscalar_tail

.Ldone:
	vzeroupper
	ret

	.size axpy, .-axpy
	.section .note.GNU-stack,"",@progbits
