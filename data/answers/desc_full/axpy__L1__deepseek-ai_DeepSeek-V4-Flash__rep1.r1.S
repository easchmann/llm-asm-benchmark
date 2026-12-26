/* axpy: y[i] = a * x[i] + y[i] for i = 0..n-1 */
	.text
	.globl	axpy
	.type	axpy, @function

axpy:
	/* System V AMD64:
	   rdi = n (long)
	   xmm0 = a (double)
	   rsi = x (const double*)
	   rdx = y (double*)
	*/

	/* Handle tail (n % 4) elements with scalar code */
	mov	%rdi, %rcx		/* rcx = n */
	and	$3, %ecx		/* rcx = n % 4 */
	je	.Lvec_loop_begin	/* if n % 4 == 0, skip scalar */

	/* Scalar tail: process (n%4) elements */
	xor	%eax, %eax		/* i = 0 */

.Lscalar_tail:
	vmovsd	(%rsi,%rax,8), %xmm1	/* load x[i] */
	vmulsd	%xmm0, %xmm1, %xmm1	/* a * x[i] */
	vaddsd	(%rdx,%rax,8), %xmm1, %xmm1	/* + y[i] */
	vmovsd	%xmm1, (%rdx,%rax,8)	/* store y[i] */
	inc	%rax
	dec	%rcx
	jne	.Lscalar_tail

	/* Update pointers and n to skip tail */
	add	%rax, %rsi		/* x += tail */
	add	%rax, %rdx		/* y += tail */
	sub	%rax, %rdi		/* n -= tail */

.Lvec_loop_begin:
	/* Check if any elements remain */
	test	%rdi, %rdi
	jz	.Ldone

	/* Process 4 doubles at a time using AVX */
	mov	%rdi, %rcx
	shr	$2, %ecx		/* number of 4-element iterations */

	/* Broadcast a to all 4 lanes of ymm0 */
	vbroadcastsd	%xmm0, %ymm0	/* ymm0 = {a, a, a, a} */

.Lvec_loop:
	/* Load x[i..i+3] and y[i..i+3] */
	vmovupd	(%rsi), %ymm1		/* x */
	vmovupd	(%rdx), %ymm2		/* y */
	/* Compute a*x + y and store to y */
	vfmadd231pd	%ymm1, %ymm0, %ymm2	/* ymm2 = ymm0 * ymm1 + ymm2 */
	vmovupd	%ymm2, (%rdx)

	add	$32, %rsi		/* advance 4 doubles (32 bytes) */
	add	$32, %rdx
	dec	%rcx
	jne	.Lvec_loop

	vzeroupper			/* clear upper halves of ymm regs */

.Ldone:
	ret

	.size	axpy, .-axpy
	.section	.note.GNU-stack,"",@progbits
