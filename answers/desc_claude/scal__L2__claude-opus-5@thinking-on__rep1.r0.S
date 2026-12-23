	.text
	.globl	scal
	.type	scal, @function
scal:
	testq	%rdi, %rdi
	jle	.Ldone

	vbroadcastsd	%xmm0, %ymm1
	movq	%rdi, %rcx
	xorq	%rax, %rax

	subq	$16, %rcx
	jb	.Lrem8

.Lloop16:
	vmulpd	(%rsi,%rax,8), %ymm1, %ymm2
	vmulpd	32(%rsi,%rax,8), %ymm1, %ymm3
	vmulpd	64(%rsi,%rax,8), %ymm1, %ymm4
	vmulpd	96(%rsi,%rax,8), %ymm1, %ymm5
	vmovupd	%ymm2, (%rsi,%rax,8)
	vmovupd	%ymm3, 32(%rsi,%rax,8)
	vmovupd	%ymm4, 64(%rsi,%rax,8)
	vmovupd	%ymm5, 96(%rsi,%rax,8)
	addq	$16, %rax
	subq	$16, %rcx
	jae	.Lloop16

.Lrem8:
	addq	$16, %rcx		/* restore remaining count */
	cmpq	$8, %rcx
	jb	.Lrem4
	vmulpd	(%rsi,%rax,8), %ymm1, %ymm2
	vmulpd	32(%rsi,%rax,8), %ymm1, %ymm3
	vmovupd	%ymm2, (%rsi,%rax,8)
	vmovupd	%ymm3, 32(%rsi,%rax,8)
	addq	$8, %rax
	subq	$8, %rcx

.Lrem4:
	cmpq	$4, %rcx
	jb	.Lrem1
	vmulpd	(%rsi,%rax,8), %ymm1, %ymm2
	vmovupd	%ymm2, (%rsi,%rax,8)
	addq	$4, %rax
	subq	$4, %rcx

.Lrem1:
	testq	%rcx, %rcx
	jz	.Lend

.Lloop1:
	vmulsd	(%rsi,%rax,8), %xmm0, %xmm2
	vmovsd	%xmm2, (%rsi,%rax,8)
	addq	$1, %rax
	decq	%rcx
	jnz	.Lloop1

.Lend:
	vzeroupper
.Ldone:
	ret
	.size	scal, .-scal
	.section	.note.GNU-stack,"",@progbits
