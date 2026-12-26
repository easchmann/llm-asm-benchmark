	.text
	.globl axpy
	.type axpy, @function

	/* void axpy(long n, double a, const double *x, double *y)
	 * rdi = n (number of elements)
	 * xmm0 = a (scalar to multiply x by)
	 * rsi = x (pointer to input vector)
	 * rdx = y (pointer to output vector, also input)
	 */

axpy:
	/* Handle the case where n <= 0 */
	cmp $0, %rdi
	jle .axpy_done

	/* Check if we can use AVX2 (process 4 doubles at once) */
	cmp $4, %rdi
	jl .axpy_sse2_setup

	/* Broadcast scalar a into ymm0 for AVX2 operations */
	vbroadcastsd %xmm0, %ymm0

	/* Process 4 doubles at a time using AVX2 */
	mov %rdi, %rax		/* rax = n */
	shr $2, %rax		/* rax = n / 4 (number of 4-double chunks) */
	mov $0, %rcx		/* rcx = element index */

.axpy_avx2_loop:
	cmp %rdi, %rcx
	jge .axpy_done

	/* Check if we have at least 4 elements left */
	mov %rdi, %r8
	sub %rcx, %r8		/* r8 = remaining elements */
	cmp $4, %r8
	jl .axpy_sse2_remainder_loop

	/* Load 4 doubles from x and y */
	vmovupd (%rsi, %rcx, 8), %ymm1	/* ymm1 = x[rcx:rcx+4] */
	vmovupd (%rdx, %rcx, 8), %ymm2	/* ymm2 = y[rcx:rcx+4] */

	/* Multiply x by a and add to y */
	vmulpd %ymm0, %ymm1, %ymm1	/* ymm1 = a * x */
	vaddpd %ymm2, %ymm1, %ymm1	/* ymm1 = y + a * x */

	/* Store result back to y */
	vmovupd %ymm1, (%rdx, %rcx, 8)

	/* Move to next chunk (4 elements) */
	add $4, %rcx
	jmp .axpy_avx2_loop

.axpy_sse2_remainder_loop:
	cmp %rdi, %rcx
	jge .axpy_done

	/* Load one double from x and y */
	movsd (%rsi, %rcx, 8), %xmm1	/* xmm1 = x[rcx] */
	movsd (%rdx, %rcx, 8), %xmm2	/* xmm2 = y[rcx] */

	/* Multiply x by a and add to y */
	mulsd %xmm0, %xmm1	/* xmm1 = a * x[rcx] */
	addsd %xmm2, %xmm1	/* xmm1 = y[rcx] + a * x[rcx] */

	/* Store result back to y */
	movsd %xmm1, (%rdx, %rcx, 8)

	/* Move to next element */
	add $1, %rcx
	jmp .axpy_sse2_remainder_loop

.axpy_sse2_setup:
	/* Handle small n (< 4) with SSE2 */
	mov $0, %rcx

.axpy_sse2_loop:
	cmp %rdi, %rcx
	jge .axpy_done

	/* Load one double from x and y */
	movsd (%rsi, %rcx, 8), %xmm1	/* xmm1 = x[rcx] */
	movsd (%rdx, %rcx, 8), %xmm2	/* xmm2 = y[rcx] */

	/* Multiply x by a and add to y */
	mulsd %xmm0, %xmm1	/* xmm1 = a * x[rcx] */
	addsd %xmm2, %xmm1	/* xmm1 = y[rcx] + a * x[rcx] */

	/* Store result back to y */
	movsd %xmm1, (%rdx, %rcx, 8)

	/* Move to next element */
	add $1, %rcx
	jmp .axpy_sse2_loop

.axpy_done:
	vzeroupper			/* Clear upper YMM state for ABI compliance */
	ret
