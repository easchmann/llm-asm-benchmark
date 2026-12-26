	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	testq	%rdi, %rdi
	jle	.Ldone

	/* r11 = current row of A, r9 = n rounded down to a multiple of 4 */
	movq	%r9, %r11
	movq	%rdi, %r9
	andq	$-4, %r9

	xorl	%r10d, %r10d		/* i = 0 */

.Lrow_loop:
	vxorpd	%ymm0, %ymm0, %ymm0	/* partial dot products for x1[i] */
	vbroadcastsd (%r8,%r10,8), %ymm4	/* y_2[i] in all four lanes */
	xorl	%eax, %eax		/* j = 0 */

.Lvector_loop:
	cmpq	%r9, %rax
	jae	.Lreduce_sum

	/* Load four consecutive elements of the current matrix row. */
	vmovupd	(%r11,%rax,8), %ymm1

	/* Accumulate A[i,j] * y_1[j]. */
	vmovupd	(%rcx,%rax,8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	/* x2[j] += A[i,j] * y_2[i]. */
	vmovupd	(%rdx,%rax,8), %ymm3
	vmulpd	%ymm4, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm3, %ymm3
	vmovupd	%ymm3, (%rdx,%rax,8)

	addq	$4, %rax
	jmp	.Lvector_loop

.Lreduce_sum:
	/* Horizontally sum the four lanes of ymm0 into xmm0[0]. */
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Lscalar_tail:
	cmpq	%rdi, %rax
	jge	.Lfinish_row

	vmovsd	(%r11,%rax,8), %xmm1

	/* Add the remaining term to the dot product. */
	vmulsd	(%rcx,%rax,8), %xmm1, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	/* Handle the same matrix element for the transpose product. */
	vmulsd	%xmm4, %xmm1, %xmm1
	vaddsd	(%rdx,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx,%rax,8)

	incq	%rax
	jmp	.Lscalar_tail

.Lfinish_row:
	/* Add the completed matrix-vector product element to x1[i]. */
	vaddsd	(%rsi,%r10,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi,%r10,8)

	/* Advance to the next row of A. */
	leaq	(%r11,%rdi,8), %r11
	incq	%r10
	cmpq	%rdi, %r10
	jl	.Lrow_loop

.Ldone:
	vzeroupper
	ret
	.size	mvt, .-mvt

	.section	.note.GNU-stack,"",@progbits
