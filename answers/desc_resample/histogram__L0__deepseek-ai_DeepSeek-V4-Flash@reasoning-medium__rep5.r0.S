/* histogram - compute histogram of data into hist */
	.text
	.globl histogram
	.type histogram, @function

histogram:
	/* Save callee-saved registers we use */
	pushq	%rbx

	/* Set up working registers:
	   r10 = n, r9 = data, r11 = nbins, r8 = hist base */
	movq	%rdi, %r10
	movq	%rsi, %r9
	movq	%rdx, %r11
	movq	%rcx, %r8

	/* ---- Zero the hist array ---- */
	movq	%r8, %rdi		/* current store pointer */
	movq	%r11, %rax
	shrq	$2, %rax		/* number of 4-long blocks */
	je	.Lzero_scalar

	vpxor	%ymm0, %ymm0, %ymm0	/* zero vector */
.Lzero_vec:
	vmovdqu	%ymm0, (%rdi)
	addq	$32, %rdi
	decq	%rax
	jnz	.Lzero_vec

.Lzero_scalar:
	movq	%r11, %rdx
	andq	$3, %rdx
	je	.Lzero_done
.Lzero_scalar_loop:
	movq	$0, (%rdi)
	addq	$8, %rdi
	decq	%rdx
	jnz	.Lzero_scalar_loop
.Lzero_done:

	/* ---- Increment histogram bins based on data ---- */
	/* Unroll loop: process 4 elements at a time */
	.p2align 4
.Lunroll:
	cmpq	$4, %r10
	jl	.Lunroll_done

	movq	(%r9), %rax
	movq	8(%r9), %rbx
	movq	16(%r9), %rcx
	movq	24(%r9), %rdx

	incq	(%r8, %rax, 8)
	incq	(%r8, %rbx, 8)
	incq	(%r8, %rcx, 8)
	incq	(%r8, %rdx, 8)

	addq	$32, %r9
	subq	$4, %r10
	jmp	.Lunroll
.Lunroll_done:

	/* Handle remaining elements */
	testq	%r10, %r10
	jz	.Ldone
	.p2align 4
.Lscalar:
	movq	(%r9), %rax
	incq	(%r8, %rax, 8)
	addq	$8, %r9
	decq	%r10
	jnz	.Lscalar

.Ldone:
	popq	%rbx
	ret

	.size	histogram, .-histogram

	/* Prevent the linker from marking the stack as non-executable */
	.section .note.GNU-stack,"",@progbits
