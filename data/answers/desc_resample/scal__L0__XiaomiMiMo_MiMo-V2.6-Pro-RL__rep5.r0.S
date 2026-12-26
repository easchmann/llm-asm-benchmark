	.file	"scal.S"

/*
	void scal(long n, double a, double *x)
	System V AMD64:  n = %rdi,  a = %xmm0,  x = %rsi

	Updates x in place:  x[i] = a * x[i],  0 <= i < n
*/

	.text
	.globl	scal
	.type	scal, @function
	.p2align	4

scal:
	testq	%rdi, %rdi
	jle	.Ldone				# be safe for n <= 0

	vbroadcastsd	%xmm0, %ymm15		# ymm15 = [a a a a]
	vmovddup	%xmm0, %xmm14		# xmm14 = [a a]   (2-wide tail)

	/* ---- scalar peel: bring x to a 32-byte boundary ---------------- */
	movq	%rsi, %rcx
	andl	$31, %ecx			# byte offset within 32B block
	jz	.Laligned
	movl	$32, %eax
	subl	%ecx, %eax			# bytes to alignment: 8, 16 or 24
	shrl	$3, %eax			# elements to peel: 1, 2 or 3
	cmpq	%rdi, %rax
	cmovae	%rdi, %rax			# never peel more than n elements
	subq	%rax, %rdi			# n -= peel
	.p2align	4
.Lpeel:
	vmulsd	(%rsi), %xmm0, %xmm1
	vmovsd	%xmm1, (%rsi)
	addq	$8, %rsi
	decq	%rax
	jnz	.Lpeel

.Laligned:
	testq	%rdi, %rdi
	jz	.Ldone

	/* ---- main loop: 8 doubles (2 vectors) per iteration ----------- */
	movq	%rdi, %rcx
	shrq	$3, %rcx			# number of 8-element blocks
	jz	.Ltail
	.p2align	4
.Lloop8:
	vmovupd	 0(%rsi), %ymm1
	vmovupd	32(%rsi), %ymm2
	vmulpd	%ymm15, %ymm1, %ymm1
	vmulpd	%ymm15, %ymm2, %ymm2
	vmovupd	%ymm1,  0(%rsi)
	vmovupd	%ymm2, 32(%rsi)
	addq	$64, %rsi
	decq	%rcx
	jnz	.Lloop8
	andq	$7, %rdi			# remaining elements: 0..7

	/* ---- tails: 4, then 2, then 1 -------------------------------- */
.Ltail:
	cmpq	$4, %rdi
	jb	.Ltail2
	vmovupd	(%rsi), %ymm1
	vmulpd	%ymm15, %ymm1, %ymm1
	vmovupd	%ymm1, (%rsi)
	addq	$32, %rsi
	subq	$4, %rdi
.Ltail2:
	cmpq	$2, %rdi
	jb	.Ltail1
	vmovupd	(%rsi), %xmm1
	vmulpd	%xmm14, %xmm1, %xmm1
	vmovupd	%xmm1, (%rsi)
	addq	$16, %rsi
	subq	$2, %rdi
.Ltail1:
	testq	%rdi, %rdi
	jz	.Ldone
	vmulsd	(%rsi), %xmm0, %xmm1
	vmovsd	%xmm1, (%rsi)

.Ldone:
	vzeroupper
	ret

	.size	scal, .-scal
	.section	.note.GNU-stack,"",@progbits
