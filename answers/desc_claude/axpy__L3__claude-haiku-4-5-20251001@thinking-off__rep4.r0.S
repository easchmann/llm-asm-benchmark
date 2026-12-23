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
	mov %rax, %rcx		/* rcx = number of full chunks */

	mov $0, %rax		/* rax = index */

.axpy_avx2_loop:
	cmp %rcx, %rax
	jge .axpy_remainder_setup

	/* Load 4 doubles from x and y */
	vmovupd (%rsi, %rax, 8), %ymm1	/* ymm1 = x[4*i:4*i+4] */
	vmovupd (%rdx, %rax, 8), %ymm2	/* ymm2 = y[4*i:4*i+4] */

	/* Multiply x by a and add to y */
	vmulpd %ymm0, %ymm1, %ymm1	/* ymm1 = a * x */
	vaddpd %ymm2, %ymm1, %ymm1	/* ymm1 = y + a * x */

	/* Store result back to y */
	vmovupd %ymm1, (%rdx, %rax, 8)

	/* Move to next chunk (4 elements) */
	add $4, %rax
	jmp .axpy_avx2_loop

.axpy_remainder_setup:
	/* Process remaining elements (0-3) */
	mov %rdi, %rax
	and $3, %rax		/* rax = n % 4 */
	jz .axpy_done

	mov %rdi, %rcx
	and $-4, %rcx		/* rcx = (n / 4) * 4 (start index for remainder) */

	/* Use SSE2 for remainder */
	mov $0, %r8		/* r8 = offset from start of remainder */

.axpy_sse2_remainder_loop:
	cmp %rax, %r8
	jge .axpy_done

	/* Load one double from x and y */
	movsd (%rsi, %rcx, 8), %xmm1	/* xmm1 = x[i] */
	movsd (%rdx, %rcx, 8), %xmm2	/* xmm2 = y[i] */

	/* Multiply x by a and add to y */
	mulsd %xmm0, %xmm1	/* xmm1 = a * x[i] */
	addsd %xmm2, %xmm1	/* xmm1 = y[i] + a * x[i] */

	/* Store result back to y */
	movsd %xmm1, (%rdx, %rcx, 8)

	/* Move to next element */
	add $1, %rcx
	add $1, %r8
	jmp .axpy_sse2_remainder_loop

.axpy_sse2_setup:
	/* Handle small n (< 4) with SSE2 */
	mov $0, %rax

.axpy_sse2_loop:
	cmp %rdi, %rax
	jge .axpy_done

	/* Load one double from x and y */
	movsd (%rsi, %rax, 8), %xmm1	/* xmm1 = x[i] */
	movsd (%rdx, %rax, 8), %xmm2	/* xmm2 = y[i] */

	/* Multiply x by a and add to y */
	mulsd %xmm0, %xmm1	/* xmm1 = a * x[i] */
	addsd %xmm2, %xmm1	/* xmm1 = y[i] + a * x[i] */

	/* Store result back to y */
	movsd %xmm1, (%rdx, %rax, 8)

	/* Move to next element */
	add $1, %rax
	jmp .axpy_sse2_loop

.axpy_done:
	vzeroupper			/* Clear upper YMM state for ABI compliance */
	ret
