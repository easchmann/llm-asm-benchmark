	.text
	.globl axpy
	.type axpy, @function
axpy:
	/* rdi = n, xmm0 = a, rsi = x, rdx = y */
	testq	%rdi, %rdi
	jle	.Ldone

	vbroadcastsd %xmm0, %ymm15	/* ymm15 = { a, a, a, a } */
	xorq	%rax, %rax		/* index i = 0 */

	/* ---- main loop: 16 elements per iteration ---- */
	movq	%rdi, %rcx
	andq	$-16, %rcx		/* rcx = n & ~15 */
	jz	.Lrem4

.Lloop16:
	vmulpd	(%rsi,%rax,8), %ymm15, %ymm0
	vmulpd	32(%rsi,%rax,8), %ymm15, %ymm1
	vmulpd	64(%rsi,%rax,8), %ymm15, %ymm2
	vmulpd	96(%rsi,%rax,8), %ymm15, %ymm3

	vaddpd	(%rdx,%rax,8), %ymm0, %ymm0
	vaddpd	32(%rdx,%rax,8), %ymm1, %ymm1
	vaddpd	64(%rdx,%rax,8), %ymm2, %ymm2
	vaddpd	96(%rdx,%rax,8), %ymm3, %ymm3

	vmovupd	%ymm0, (%rdx,%rax,8)
	vmovupd	%ymm1, 32(%rdx,%rax,8)
	vmovupd	%ymm2, 64(%rdx,%rax,8)
	vmovupd	%ymm3, 96(%rdx,%rax,8)

	addq	$16, %rax
	cmpq	%rcx, %rax
	jb	.Lloop16

	/* ---- 4 elements per iteration ---- */
.Lrem4:
	movq	%rdi, %rcx
	andq	$-4, %rcx		/* rcx = n & ~3 */
	cmpq	%rcx, %rax
	jae	.Lrem1

.Lloop4:
	vmulpd	(%rsi,%rax,8), %ymm15, %ymm0
	vaddpd	(%rdx,%rax,8), %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx,%rax,8)
	addq	$4, %rax
	cmpq	%rcx, %rax
	jb	.Lloop4

	/* ---- scalar tail ---- */
.Lrem1:
	cmpq	%rdi, %rax
	jae	.Lend

.Lloop1:
	vmovsd	(%rsi,%rax,8), %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vaddsd	(%rdx,%rax,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx,%rax,8)
	addq	$1, %rax
	cmpq	%rdi, %rax
	jb	.Lloop1

.Lend:
	vzeroupper
.Ldone:
	ret
	.size	axpy, .-axpy
	.section	.note.GNU-stack,"",@progbits
