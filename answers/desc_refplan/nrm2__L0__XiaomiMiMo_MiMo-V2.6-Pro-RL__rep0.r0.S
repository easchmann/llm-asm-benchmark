	.file	"nrm2.S"

	.text
	.globl	nrm2
	.type	nrm2, @function
	.p2align 4
nrm2:
	/* rdi = n, rsi = &x[0]; result in xmm0 */
	vxorpd	%ymm0, %ymm0, %ymm0		/* vector accumulator of squares */
	xorl	%ecx, %ecx			/* i = 0 */
	movq	%rdi, %rax
	andq	$-4, %rax			/* rax = n & ~3 */

	.p2align 4
.Lvec:
	cmpq	%rax, %rcx
	jae	.Lreduce
	vmovupd	(%rsi, %rcx, 8), %ymm1		/* x[i .. i+3] (unaligned) */
	vmulpd	%ymm1, %ymm1, %ymm1		/* x[j]*x[j] */
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %rcx
	jmp	.Lvec

	.p2align 4
.Lreduce:
	/* horizontal sum of the four lanes of ymm0 -> low lane of xmm0 */
	vextractf128	$1, %ymm0, %xmm1	/* upper 128 bits */
	vaddpd	%xmm1, %xmm0, %xmm0		/* 4 lanes -> 2 lanes */
	vunpckhpd	%xmm0, %xmm0, %xmm1	/* xmm1.low = xmm0.high */
	vaddsd	%xmm1, %xmm0, %xmm0		/* 2 lanes -> 1 lane */

	.p2align 4
.Lscalar:
	cmpq	%rdi, %rcx
	jge	.Ldone
	vmovsd	(%rsi, %rcx, 8), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$1, %rcx
	jmp	.Lscalar

	.p2align 4
.Ldone:
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vzeroupper
	ret

	.size	nrm2, .-nrm2

	.section	.note.GNU-stack,"",@progbits
