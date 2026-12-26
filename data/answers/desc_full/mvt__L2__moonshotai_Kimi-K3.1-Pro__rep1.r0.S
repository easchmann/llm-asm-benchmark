	.text
	.globl	mvt
	.type	mvt, @function
	.p2align	4
mvt:
	pushq	%rbx

	/* rbx = row size in bytes. */
	movq	%rdi, %rbx
	shlq	$3, %rbx

	xorl	%r10d, %r10d		/* i = 0 */

.Lrow_loop:
	vxorpd	%ymm0, %ymm0, %ymm0	/* first dot-product accumulator */
	vxorpd	%ymm1, %ymm1, %ymm1	/* second dot-product accumulator */
	vbroadcastsd (%r8,%r10,8), %ymm2	/* y_2[i] */
	xorl	%r11d, %r11d		/* j = 0 */

	/* Process eight columns per iteration. */
	movq	%rdi, %rax
	andq	$-8, %rax

.Lloop8_check:
	cmpq	%rax, %r11
	jae	.Lloop8_done

	vmovupd	(%r9,%r11,8), %ymm3
	vmovupd	32(%r9,%r11,8), %ymm6

	/* Accumulate A[i,j] * y_1[j] for x1[i]. */
	vmulpd	(%rcx,%r11,8), %ymm3, %ymm4
	vmulpd	32(%rcx,%r11,8), %ymm6, %ymm7
	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm7, %ymm1, %ymm1

	/* Add A[i,j] * y_2[i] to x2[j]. */
	vmovupd	(%rdx,%r11,8), %ymm4
	vmovupd	32(%rdx,%r11,8), %ymm5
	vmulpd	%ymm2, %ymm3, %ymm3
	vmulpd	%ymm2, %ymm6, %ymm6
	vaddpd	%ymm3, %ymm4, %ymm4
	vaddpd	%ymm6, %ymm5, %ymm5
	vmovupd	%ymm4, (%rdx,%r11,8)
	vmovupd	%ymm5, 32(%rdx,%r11,8)

	addq	$8, %r11
	jmp	.Lloop8_check

.Lloop8_done:
	vaddpd	%ymm1, %ymm0, %ymm0

	/* Process one final four-column block, if present. */
	movq	%rdi, %rax
	andq	$-4, %rax
	cmpq	%rax, %r11
	jae	.Lreduce

	vmovupd	(%r9,%r11,8), %ymm3
	vmulpd	(%rcx,%r11,8), %ymm3, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	vmovupd	(%rdx,%r11,8), %ymm5
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm5, %ymm5
	vmovupd	%ymm5, (%rdx,%r11,8)

	addq	$4, %r11

.Lreduce:
	/* Horizontally reduce the four dot-product accumulator lanes. */
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	/* Handle the remaining zero to three columns scalarly. */
.Lscalar_tail:
	cmpq	%rdi, %r11
	jae	.Lrow_done

	vmovsd	(%r9,%r11,8), %xmm3
	vmulsd	(%rcx,%r11,8), %xmm3, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0

	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	(%rdx,%r11,8), %xmm3, %xmm3
	vmovsd	%xmm3, (%rdx,%r11,8)

	incq	%r11
	jmp	.Lscalar_tail

.Lrow_done:
	/* x1[i] += dot(A row i, y_1). */
	vaddsd	(%rsi,%r10,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi,%r10,8)

	addq	%rbx, %r9		/* advance to the next row of A */
	incq	%r10
	cmpq	%rdi, %r10
	jb	.Lrow_loop

	vzeroupper
	popq	%rbx
	ret

	.size	mvt, .-mvt
	.section	.note.GNU-stack,"",@progbits
