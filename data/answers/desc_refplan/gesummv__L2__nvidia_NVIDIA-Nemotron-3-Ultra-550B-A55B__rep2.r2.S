.text
.globl	gesummv
.type	gesummv,@function
gesummv:
	/* System V AMD64 ABI:
	 *   rdi = n
	 *   rsi = A
	 *   rdx = B
	 *   rcx = tmp
	 *   r8  = x
	 *   r9  = y
	 *   xmm0 = alpha
	 *   xmm1 = beta
	 */

	/* rax = n & -4 (largest multiple of 4 <= n) */
	mov	%rdi, %rax
	and	$-4, %rax

	/* r10 = row index i */
	xor	%r10, %r10

row_loop:
	/* Scalar accumulators for A*x and B*x */
	vxorpd	%xmm2, %xmm2, %xmm2		/* sumA */
	vxorpd	%xmm3, %xmm3, %xmm3		/* sumB */

	/* r11 = column index j */
	xor	%r11, %r11

vector_loop:
	cmp	%rax, %r11
	jge	scalar_loop

	/* Load 4 elements of x */
	vmovupd	(%r8,%r11,8), %ymm4

	/* A part: multiply and reduce to scalar */
	vmovupd	(%rsi,%r11,8), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vextractf128	$1, %ymm5, %xmm4
	vaddpd		%xmm4, %xmm5, %xmm5
	vhaddpd		%xmm5, %xmm5, %xmm5
	vaddsd		%xmm5, %xmm2, %xmm2

	/* B part: multiply and reduce to scalar */
	vmovupd	(%rdx,%r11,8), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vextractf128	$1, %ymm5, %xmm4
	vaddpd		%xmm4, %xmm5, %xmm5
	vhaddpd		%xmm5, %xmm5, %xmm5
	vaddsd		%xmm5, %xmm3, %xmm3

	add	$4, %r11
	jmp	vector_loop

scalar_loop:
	cmp	%rdi, %r11
	jge	end_scalar

	/* Load scalar x[j] */
	vmovsd	(%r8,%r11,8), %xmm4

	/* A part */
	vmovsd	(%rsi,%r11,8), %xmm5
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2

	/* B part */
	vmovsd	(%rdx,%r11,8), %xmm5
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3

	inc	%r11
	jmp	scalar_loop

end_scalar:
	/* tmp[i] = sumA */
	vmovsd	%xmm2, (%rcx,%r10,8)

	/* y[i] = alpha * sumA + beta * sumB */
	vmulsd	%xmm0, %xmm2, %xmm4		/* alpha * sumA */
	vmulsd	%xmm1, %xmm3, %xmm5		/* beta  * sumB */
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r9,%r10,8)

	/* Advance row pointers by n*8 bytes */
	lea	(%rsi,%rdi,8), %rsi
	lea	(%rdx,%rdi,8), %rdx

	/* Next row */
	inc	%r10
	cmp	%rdi, %r10
	jl	row_loop

	vzeroupper
	ret

.size	gesummv, .-gesummv
