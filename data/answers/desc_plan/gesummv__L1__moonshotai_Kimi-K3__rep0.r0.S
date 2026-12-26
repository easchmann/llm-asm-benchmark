/*
 * gesummv:  tmp[i] = sum_j A[i][j]*x[j]
 *           y[i]   = alpha*tmp[i] + beta*sum_j B[i][j]*x[j]
 *
 * System V AMD64 argument registers:
 *   rdi = n, xmm0 = alpha, xmm1 = beta,
 *   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
 *
 * Uses only caller-saved registers; no stack frame, no calls.
 * AVX (VEX) 4-wide inner loop + scalar tail. No AVX-512, no FMA.
 */

	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	leaq	(,%rdi,8), %r10		/* r10 = 8*n        = row stride / row length in bytes */
	movq	%rdi, %r11
	andq	$-4, %r11
	shlq	$3, %r11		/* r11 = 8*(n & -4) = vector-loop byte bound */

.Lrow_loop:
	vxorpd	%ymm2, %ymm2, %ymm2	/* ymm2: accumulator for A[i][:] . x */
	vxorpd	%ymm3, %ymm3, %ymm3	/* ymm3: accumulator for B[i][:] . x */
	xorl	%eax, %eax		/* rax:  byte offset within the row */

	/* ---- vector inner loop: 4 doubles per iteration ---- */
	cmpq	%r11, %rax
	jae	.Lreduce		/* skip when n < 4 (r11 == 0) */
.Lvec_loop:
	vmovupd	(%r8,%rax), %ymm4	/* x[j..j+3] */
	vmovupd	(%rsi,%rax), %ymm5	/* A[i][j..j+3] */
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2
	vmovupd	(%rdx,%rax), %ymm6	/* B[i][j..j+3] */
	vmulpd	%ymm4, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm3, %ymm3
	addq	$32, %rax
	cmpq	%r11, %rax
	jb	.Lvec_loop

	/* ---- horizontal reductions (harmless if accumulators are zero) ---- */
.Lreduce:
	vextractf128 $1, %ymm2, %xmm5	/* sumA: fold 4 lanes into 1 */
	vaddpd	%xmm5, %xmm2, %xmm2
	vunpckhpd %xmm2, %xmm2, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2	/* xmm2 = sumA */

	vextractf128 $1, %ymm3, %xmm6	/* sumB: fold 4 lanes into 1 */
	vaddpd	%xmm6, %xmm3, %xmm3
	vunpckhpd %xmm3, %xmm3, %xmm6
	vaddsd	%xmm6, %xmm3, %xmm3	/* xmm3 = sumB */

	/* ---- scalar tail loop: n mod 4 remaining elements ---- */
	cmpq	%r10, %rax
	jae	.Lcombine		/* skip when n % 4 == 0 */
.Ltail_loop:
	vmovsd	(%r8,%rax), %xmm4	/* x[j] */
	vmulsd	(%rsi,%rax), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2
	vmulsd	(%rdx,%rax), %xmm4, %xmm6
	vaddsd	%xmm6, %xmm3, %xmm3
	addq	$8, %rax
	cmpq	%r10, %rax
	jb	.Ltail_loop

	/* ---- tmp[i] and y[i] ---- */
.Lcombine:
	vmovsd	%xmm2, (%rcx)		/* tmp[i] = sumA (store before scaling) */
	vmulsd	%xmm0, %xmm2, %xmm2	/* alpha * tmp[i] */
	vmulsd	%xmm1, %xmm3, %xmm3	/* beta  * sumB */
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r9)		/* y[i] = alpha*tmp[i] + beta*sumB */

	/* ---- advance to next row ---- */
	addq	%r10, %rsi		/* A row base += 8*n */
	addq	%r10, %rdx		/* B row base += 8*n */
	addq	$8, %rcx		/* &tmp[i] -> &tmp[i+1] */
	addq	$8, %r9			/* &y[i]   -> &y[i+1]   */
	decq	%rdi
	jne	.Lrow_loop

	vzeroupper			/* we used ymm registers */
	ret
	.size	gesummv, .-gesummv

	.section .note.GNU-stack,"",@progbits
