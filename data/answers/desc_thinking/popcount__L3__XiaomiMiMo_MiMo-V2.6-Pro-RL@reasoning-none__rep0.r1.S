	.file	"popcount.c"
	.text
	.globl	popcount
	.type	popcount, @function
popcount:
	pushq	%rbx
	xorl	%ebx, %ebx
1:
	.load_and_count:
	// scalar approach? Let's use SSE2 for 2 qwords at a time -> actually use AVX2 for 4 qwords.
	// Use AVX2 to process 4 chunks of 64-bit values at a time.
	// popcount for 64-bit each using SWAR parallel within 64-bit lanes, using ymm registers.
	movq	(%rdi,%rbx,8), %rax
	movq	%rax, %rdx
	shrq	$1, %rdx
	movabsq	$0x5555555555555555, %rcx
	andq	%rcx, %rdx
	subq	%rdx, %rax
	movabsq	$0x3333333333333333, %rdx
	movq	%rax, %rcx
	shrq	$2, %rcx
	andq	%rdx, %rcx
	andq	%rdx, %rax
	addq	%rcx, %rax
	movq	%rax, %rdx
	shrq	$4, %rdx
	addq	%rax, %rdx
	movabsq	$0x0f0f0f0f0f0f0f0f, %rax
	andq	%rax, %rdx
	movabsq	$0x0101010101010101, %rax
	imulq	%rax, %rdx
	shrq	$56, %rdx
	movq	%rdx, (%rsi,%rbx,8)
	incq	%rbx
	cmpq	%rbx, %rdi
	jg	1b
	popq	%rbx
	ret
	.size	popcount, .-popcount
	.section	.note.GNU-stack,"",@progbits
