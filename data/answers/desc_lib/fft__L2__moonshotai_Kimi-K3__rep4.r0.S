	.text
	.globl	fft
	.type	fft, @function
	.p2align	4

fft:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* n = 1: y[0] = x[0]. */
	cmpq	$1, %rdi
	jne	.Lfft_bit_reverse

	vmovupd	(%rdx), %xmm0
	vmovupd	%xmm0, (%rcx)
	jmp	.Lfft_finish

	/*
	 * Reorder x into y so that y[i] = x[reverse_bits(i)].
	 *
	 * r8 = output index i
	 * r9 = corresponding bit-reversed input index j
	 */
.Lfft_bit_reverse:
	xorq	%r8, %r8
	xorq	%r9, %r9

.Lfft_copy_loop:
	leaq	(%r9,%r9), %rax
	vmovupd	(%rdx,%rax,8), %xmm0
	leaq	(%r8,%r8), %r10
	vmovupd	%xmm0, (%rcx,%r10,8)

	incq	%r8
	cmpq	%rdi, %r8
	jae	.Lfft_first_stage

	/* Advance the bit-reversed index. */
	movq	%rdi, %r10
	shrq	$1, %r10

.Lfft_reverse_test:
	testq	%r10, %r9
	jz	.Lfft_reverse_add
	xorq	%r10, %r9
	shrq	$1, %r10
	jz	.Lfft_copy_loop
	jmp	.Lfft_reverse_test

.Lfft_reverse_add:
	addq	%r10, %r9
	jmp	.Lfft_copy_loop

	/*
	 * r15 = y + 16*n, the end of the y array.
	 */
.Lfft_first_stage:
	movq	%rdi, %rax
	shlq	$4, %rax
	leaq	(%rcx,%rax), %r15

	/*
	 * Length-2 butterflies.  Every twiddle factor is 1, so:
	 *   a' = a + b
	 *   b' = a - b
	 */
	movq	%rcx, %r10

.Lfft_stage2:
	vmovupd	(%r10), %xmm0
	vmovupd	16(%r10), %xmm1
	vmovapd	%xmm0, %xmm2
	vaddpd	%xmm1, %xmm0, %xmm0
	vsubpd	%xmm1, %xmm2, %xmm2
	vmovupd	%xmm0, (%r10)
	vmovupd	%xmm2, 16(%r10)

	addq	$32, %r10
	cmpq	%r15, %r10
	jb	.Lfft_stage2

	cmpq	$2, %rdi
	je	.Lfft_finish

	/*
	 * Remaining stages with lengths m = 4, 8, ..., n.
	 *
	 * rbx = butterfly span m
	 * r12 = m/2
	 * r13 = n/m, the stride into tw
	 * r14 = address of the current span
	 *
	 * For each block, process two adjacent values of k at once.
	 * A YMM register therefore contains two complex values.
	 *
	 * r8  = byte offset of the two lower butterflies
	 * r9  = byte offset of the two twiddle values
	 * r10 = 16 * (n/m)
	 * r11 = 16 * (m/2)
	 */
	movq	$4, %rbx
	movq	%rdi, %r13
	shrq	$2, %r13

.Lfft_stage:
	movq	%rbx, %r12
	shrq	$1, %r12

	movq	%r12, %r11
	shlq	$4, %r11		/* upper-half byte offset */

	movq	%r13, %r10
	shlq	$4, %r10		/* twiddle byte stride per k */

	movq	%rcx, %r14

.Lfft_block:
	xorq	%r8, %r8
	xorq	%r9, %r9

.Lfft_butterflies:
	/*
	 * A contains y[i+k] and y[i+k+1].
	 * B contains y[i+k+m/2] and y[i+k+1+m/2].
	 */
	leaq	(%r8,%r11), %rax
	vmovupd	(%r14,%r8), %ymm0
	vmovupd	(%r14,%rax), %ymm1

	/* Load tw[k*step] and tw[(k+1)*step] into one YMM register. */
	vmovupd	(%rsi,%r9), %xmm4
	leaq	(%r9,%r10), %rdx
	vmovupd	(%rsi,%rdx), %xmm5
	vinserti128	$1, %xmm5, %ymm4, %ymm4

	/*
	 * For B = (br,bi), W = (wr,wi):
	 *
	 *   B*W = (br*wr - bi*wi, br*wi + bi*wr)
	 *
	 * ymm2 = duplicated wr in all elements
	 * ymm3 = duplicated wi in all elements
	 * ymm5 = B with real and imaginary parts interchanged
	 */
	vpermilpd	$0x00, %ymm4, %ymm2
	vpermilpd	$0x0f, %ymm4, %ymm3
	vshufpd	$0x05, %ymm1, %ymm1, %ymm5

	vmulpd	%ymm2, %ymm1, %ymm6
	vmulpd	%ymm3, %ymm5, %ymm7
	vaddsubpd	%ymm7, %ymm6, %ymm6

	/* Store A + B*W below and A - B*W above. */
	vaddpd	%ymm6, %ymm0, %ymm5
	vsubpd	%ymm6, %ymm0, %ymm7
	vmovupd	%ymm5, (%r14,%r8)
	vmovupd	%ymm7, (%r14,%rax)

	addq	$32, %r8
	addq	%r10, %r9
	addq	%r10, %r9
	cmpq	%r11, %r8
	jb	.Lfft_butterflies

	/* The span is m complex numbers = 32 * (m/2) bytes. */
	addq	%r11, %r14
	addq	%r11, %r14
	cmpq	%r15, %r14
	jb	.Lfft_block

	cmpq	%rbx, %rdi
	je	.Lfft_finish

	shlq	$1, %rbx
	shrq	$1, %r13
	jmp	.Lfft_stage

.Lfft_finish:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	fft, .-fft
	.section	.note.GNU-stack,"",@progbits
