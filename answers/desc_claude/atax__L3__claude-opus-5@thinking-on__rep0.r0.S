/* call-id: 994884 */
/* atax: y = A^T * (A * x), A is m x n row-major */

	.text
	.globl atax
	.type atax, @function
atax:
	pushq	%r12
	pushq	%r13

	/* rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp */
	testq	%rdi, %rdi
	jle	.Ldone
	testq	%rsi, %rsi
	jle	.Ldone

	movq	%rsi, %r10
	andq	$-4, %r10		/* n rounded down to multiple of 4 */
	movq	%rsi, %r13
	andq	$-8, %r13		/* n rounded down to multiple of 8 */

	/* ---- zero y[0..n-1] ---- */
	vxorpd	%ymm0, %ymm0, %ymm0
	xorq	%rax, %rax
.Lz4:
	cmpq	%r10, %rax
	jge	.Lz1
	vmovupd	%ymm0, (%r8,%rax,8)
	addq	$4, %rax
	jmp	.Lz4
.Lz1:
	cmpq	%rsi, %rax
	jge	.Lzdone
	vmovsd	%xmm0, (%r8,%rax,8)
	incq	%rax
	jmp	.Lz1
.Lzdone:

	/* ---- main loop over rows ---- */
	movq	%rdx, %r11		/* row pointer */
	movq	%rdi, %r12		/* rows remaining */

.Lrow:
	/* -- tmp_i = dot(A_row, x) -- */
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	xorq	%rax, %rax
.Ldot8:
	cmpq	%r13, %rax
	jge	.Ldot4
	vmovupd	(%r11,%rax,8), %ymm3
	vmovupd	32(%r11,%rax,8), %ymm4
	vmulpd	(%rcx,%rax,8), %ymm3, %ymm3
	vmulpd	32(%rcx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm4, %ymm2, %ymm2
	addq	$8, %rax
	jmp	.Ldot8
.Ldot4:
	vaddpd	%ymm2, %ymm1, %ymm1
.Ldot4l:
	cmpq	%r10, %rax
	jge	.Ldoth
	vmovupd	(%r11,%rax,8), %ymm3
	vmulpd	(%rcx,%rax,8), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1
	addq	$4, %rax
	jmp	.Ldot4l
.Ldoth:
	/* horizontal sum of ymm1 into xmm0 */
	vextractf128 $1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vunpckhpd %xmm1, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm0
.Ldot1:
	cmpq	%rsi, %rax
	jge	.Ldotdone
	vmovsd	(%r11,%rax,8), %xmm3
	vmulsd	(%rcx,%rax,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0
	incq	%rax
	jmp	.Ldot1
.Ldotdone:
	vmovsd	%xmm0, (%r9)		/* record intermediate in tmp */
	addq	$8, %r9

	/* -- y += tmp_i * A_row -- */
	vbroadcastsd %xmm0, %ymm5
	xorq	%rax, %rax
.Lax8:
	cmpq	%r13, %rax
	jge	.Lax4
	vmovupd	(%r11,%rax,8), %ymm3
	vmovupd	32(%r11,%rax,8), %ymm4
	vmulpd	%ymm5, %ymm3, %ymm3
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	(%r8,%rax,8), %ymm3, %ymm3
	vaddpd	32(%r8,%rax,8), %ymm4, %ymm4
	vmovupd	%ymm3, (%r8,%rax,8)
	vmovupd	%ymm4, 32(%r8,%rax,8)
	addq	$8, %rax
	jmp	.Lax8
.Lax4:
	cmpq	%r10, %rax
	jge	.Lax1
	vmovupd	(%r11,%rax,8), %ymm3
	vmulpd	%ymm5, %ymm3, %ymm3
	vaddpd	(%r8,%rax,8), %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%rax,8)
	addq	$4, %rax
	jmp	.Lax4
.Lax1:
	cmpq	%rsi, %rax
	jge	.Laxdone
	vmovsd	(%r11,%rax,8), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vaddsd	(%r8,%rax,8), %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%rax,8)
	incq	%rax
	jmp	.Lax1
.Laxdone:
	leaq	(%r11,%rsi,8), %r11	/* next row */
	decq	%r12
	jnz	.Lrow

.Ldone:
	vzeroupper
	popq	%r13
	popq	%r12
	ret
	.size	atax, .-atax
	.section	.note.GNU-stack,"",@progbits
