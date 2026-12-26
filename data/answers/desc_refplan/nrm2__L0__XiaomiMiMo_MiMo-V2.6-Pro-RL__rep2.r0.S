	.file	"nrm2.S"
	.text
	.globl	nrm2
	.type	nrm2, @function
	.p2align 4
nrm2:
	/* rdi = n, rsi = x, result in xmm0 */

	vxorpd	%ymm0, %ymm0, %ymm0		/* vector accumulator = 0.0 */

	movq	%rdi, %rax
	andq	$-4, %rax			/* rax = n & -4  (vector bound) */
	xorl	%ecx, %ecx			/* i = 0 */

	testq	%rax, %rax
	jz	.Lscalar			/* n < 4: nothing to vectorize */

	.p2align 4
.Lvloop:
	vmovupd	(%rsi,%rcx,8), %ymm1		/* ymm1 = x[i..i+3] */
	vmulpd	%ymm1, %ymm1, %ymm1		/* ymm1 = x[i..i+3]^2 */
	vaddpd	%ymm1, %ymm0, %ymm0		/* ymm0 += ... */
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jl	.Lvloop

	/* reduce 4 lanes of ymm0 into the low lane of xmm0 */
	vextractf128 $1, %ymm0, %xmm1		/* xmm1 = upper 128 bits */
	vaddpd	%xmm1, %xmm0, %xmm0		/* xmm0 = 2-lane partial sums */
	vpermilpd $1, %xmm0, %xmm1		/* swap the two doubles */
	vaddsd	%xmm1, %xmm0, %xmm0		/* low lane = full sum */

.Lscalar:
	cmpq	%rdi, %rcx
	jge	.Ldone

	.p2align 4
.Lsloop:
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rcx
	cmpq	%rdi, %rcx
	jl	.Lsloop

.Ldone:
	vsqrtsd	%xmm0, %xmm0, %xmm0		/* sqrt(s) */
	vzeroupper
	ret

	.size	nrm2, .-nrm2

	.section	.note.GNU-stack,"",@progbits
