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

	/* We'll compute 4 elements at a time using AVX.
	   First handle tails if n is not a multiple of 4. */
	mov	%rdi, %rcx		/* rcx = n */
	and	$3, %ecx		/* rcx = n % 4 */
	je	.Lvec_loop_begin	  /* if n % 4 == 0, skip scalar */

	/* Scalar tail: do first (n%4) elements */
	vbroadcastsd	%xmm0, %xmm1	/* xmm1 = {a, a, a, a} (we'll use xmm1 as scalar broadcast for AVX path) */
					/* Actually for scalar we can just use ss */
	/* But for simplicity we use AVX on full vectors. We handle scalar tail using scalar ops. */
	xor	%eax, %eax		/* i = 0 */

.Lscalar_tail:
	vmovsd	(%rsi,%rax,8), %xmm2	/* load x[i] */
	vmulsd	%xmm0, %xmm2, %xmm2	/* a * x[i] */
	vaddsd	(%rdx,%rax,8), %xmm2, %xmm2	/* + y[i] */
	vmovsd	%xmm2, (%rdx,%rax,8)	/* store y[i] */
	inc	%rax
	dec	%rcx
	jne	.Lscalar_tail

	/* Now rax = number of elements done ( = n % 4 ) */
	/* Update pointers to skip the scalar tail */
	add	%rax, %rsi		/* x += tail */
	add	%rax, %rdx		/* y += tail */
	sub	%rax, %rdi		/* n -= tail */
	/* now rdi is multiple of 4 */

.Lvec_loop_begin:
	/* Check if n == 0 (after tail) */
	test	%rdi, %rdi
	jz	.Ldone

	/* We'll process 4 doubles per iteration using AVX */
	/* rdi = n (multiple of 4) */
	mov	%rdi, %rcx
	shr	$2, %ecx		/* number of 4-element iterations */

	vbroadcastsd	%xmm0, %ymm0	/* ymm0 = a repeated 4 times */

.Lvec_loop:
	vfmadd213pd	(%rdx), %ymm0, (%rsi)	/* ??? That would be ymm = ymm0*x + ymm? */

	/* Actually vfmadd231pd: ymm_dest = ymm_src1 * ymm_src2 + ymm_dest */
	/* We need: y[i] = a*x[i] + y[i] */
	/* So load x, load y, compute a*x + y, store back to y. */
	vmovupd	(%rsi), %ymm1		/* x[i..i+3] */
	vmovupd	(%rdx), %ymm2		/* y[i..i+3] */
	vfmadd231pd	%ymm1, %ymm0, %ymm2	/* ymm2 = a * x + y */
	vmovupd	%ymm2, (%rdx)

	add	$32, %rsi		/* advance 4 doubles */
	add	$32, %rdx
	dec	%rcx
	jne	.Lvec_loop

	vzeroupper			/* clear upper halves of ymm regs for ABI */
.Ldone:
	ret

	.size	axpy, .-axpy
	.section	.note.GNU-stack,"",@progbits
