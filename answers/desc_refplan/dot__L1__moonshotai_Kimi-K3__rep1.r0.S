/* double dot(long n, const double *x, const double *y)
 * rdi = n, rsi = x, rdx = y; result returned in xmm0.
 * System V x86-64 ABI; uses only caller-saved registers.
 * AVX: 4-lane accumulator, scalar tail. No FMA.
 * Numerical note: lane-wise accumulation changes the addition order,
 * so the result may differ from a strictly sequential sum in the low bits.
 */
	.text
	.globl	dot
	.type	dot, @function
dot:
	vxorpd	%ymm0, %ymm0, %ymm0	/* ymm0 = vector accumulator = 0 */
	xorl	%ecx, %ecx		/* i = 0 */
	movq	%rdi, %rax
	andq	$-4, %rax		/* rax = n rounded down to a multiple of 4 */

.Lvec_loop:				/* process 4 doubles per iteration */
	cmpq	%rax, %rcx
	jge	.Lreduce
	vmovupd	(%rsi,%rcx,8), %ymm1	/* x[i..i+3]          */
	vmulpd	(%rdx,%rcx,8), %ymm1, %ymm1 /* x[i]*y[i] ...      */
	vaddpd	%ymm1, %ymm0, %ymm0	/* accumulate         */
	addq	$4, %rcx
	jmp	.Lvec_loop

.Lreduce:				/* fold 4 lanes of ymm0 into xmm0 low lane */
	vextractf128 $1, %ymm0, %xmm1	/* xmm1 = high half   */
	vaddpd	%xmm1, %xmm0, %xmm0	/* lane0+lane2, lane1+lane3 */
	vunpckhpd %xmm0, %xmm0, %xmm1	/* xmm1 low = xmm0 high lane */
	vaddsd	%xmm1, %xmm0, %xmm0	/* scalar total in xmm0 low */

.Lscalar_loop:				/* tail: remaining n mod 4 elements */
	cmpq	%rdi, %rcx
	jge	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	(%rdx,%rcx,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rcx
	jmp	.Lscalar_loop

.Ldone:
	vzeroupper			/* clears ymm upper halves, keeps xmm0 */
	ret
	.size	dot, .-dot

	.section .note.GNU-stack,"",@progbits
