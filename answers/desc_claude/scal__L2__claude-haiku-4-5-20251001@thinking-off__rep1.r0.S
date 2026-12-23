	.text
	.globl scal
	.type scal, @function

scal:
	/* Arguments:
	   rdi = n (number of elements)
	   xmm0 = a (scalar, as double)
	   rsi = x (pointer to array of doubles)
	*/

	/* Handle edge case where n <= 0 */
	cmp $0, %rdi
	jle .L_end

	/* Broadcast scalar 'a' to all elements of xmm0 */
	movsd %xmm0, %xmm0  /* ensure xmm0 has the scalar in low 64 bits */

	/* Check if we can use AVX2 (process 4 doubles at a time) */
	cmp $4, %rdi
	jl .L_sse_loop

	/* AVX2 path: process 4 doubles per iteration using vmovapd and vmulpd */
	vbroadcastsd %xmm0, %ymm0  /* broadcast scalar to all 4 doubles in ymm0 */

	mov %rdi, %rax       /* rax = n */
	shr $2, %rax         /* rax = n / 4 (number of 4-element chunks) */

.L_avx2_loop:
	vmovapd (%rsi), %ymm1       /* load 4 doubles from x */
	vmulpd %ymm0, %ymm1, %ymm1  /* multiply by scalar */
	vmovapd %ymm1, (%rsi)       /* store back */
	add $32, %rsi                /* move to next 4 elements (4 * 8 bytes) */
	dec %rax
	jnz .L_avx2_loop

	/* Handle remaining elements (n % 4) */
	and $3, %rdi         /* rdi = n % 4 */
	jz .L_end

	/* Fall through to SSE loop for remaining elements */
.L_sse_loop:
	movsd (%rsi), %xmm1         /* load double from x */
	mulsd %xmm0, %xmm1          /* multiply by scalar */
	movsd %xmm1, (%rsi)         /* store back */
	add $8, %rsi                 /* move to next element */
	dec %rdi
	jnz .L_sse_loop

.L_end:
	vzeroupper               /* clear upper lanes of AVX registers */
	ret

	.size scal, .-scal
