	.text
	.globl	popcount
	.type	popcount, @function
popcount:
	# Save callee-saved registers
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14

	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# a
	movq	%rdx, %r14		# counts

	movq	%rdi, %r8		# vector loop count
	andq	$-4, %r8
	je	.scalar_start

	# Broadcast 64-bit masks to ymm
	vpxor	%xmm1, %xmm1, %xmm1

	movabsq	$0x5555555555555555, %r10
	movabsq	$0x3333333333333333, %r11
	movabsq	$0x0F0F0F0F0F0F0F0F, %rcx

	vmovq	%r10, %xmm5
	vpbroadcastq	%xmm5, %ymm5
	vmovq	%r11, %xmm6
	vpbroadcastq	%xmm6, %ymm6
	vmovq	%rcx, %xmm7
	vpbroadcastq	%xmm7, %ymm7

.loop_vector:
	vmovdqu	(%r13), %ymm0

	# Parallel popcount (8-bit lanes), 3 reduction steps
	vpsrld	$1, %ymm0, %ymm2
	vpand	%ymm5, %ymm2, %ymm2
	vpand	%ymm5, %ymm0, %ymm3
	vpaddb	%ymm3, %ymm2, %ymm0

	vpsrld	$2, %ymm0, %ymm2
	vpand	%ymm6, %ymm2, %ymm2
	vpand	%ymm6, %ymm0, %ymm3
	vpaddb	%ymm3, %ymm2, %ymm0

	vpsrld	$4, %ymm0, %ymm2
	vpand	%ymm7, %ymm2, %ymm2
	vpand	%ymm7, %ymm0, %ymm3
	vpaddb	%ymm3, %ymm2, %ymm0

	# Horizontal sum of bytes per 64-bit word -> vpsadbw
	vpsadbw	%ymm1, %ymm0, %ymm2

	vmovdqu	%ymm2, (%r14)
	addq	$32, %r13
	addq	$32, %r14
	subq	$4, %r8
	jne	.loop_vector

	# Remaining elements = n mod 4 -> handle scalar
	movq	%r12, %r8
	andq	$3, %r8

.scalar_start:
	testq	%r8, %r8
	jle	.done

	movabsq	$0x5555555555555555, %r9
	movabsq	$0x3333333333333333, %r10
	movabsq	$0x0F0F0F0F0F0F0F0F, %r11

.scalar_loop:
	movq	(%r13), %rax
	movq	%rax, %rcx
	shrq	$1, %rcx
	andq	%r9, %rcx
	andq	%r9, %rax
	addq	%rcx, %rax

	movq	%rax, %rcx
	shrq	$2, %rcx
	andq	%r10, %rcx
	andq	%r10, %rax
	addq	%rcx, %rax

	movq	%rax, %rcx
	shrq	$4, %rcx
	andq	%r11, %rcx
	andq	%r11, %rax
	addq	%rcx, %rax

	# Fold into 32-bit
	movq	%rax, %rcx
	shrq	$32, %rcx
	addq	%rcx, %rax

	# Fold into 16-bit
	movq	%rax, %rcx
	shrq	$16, %rcx
	addq	%rcx, %rax

	# Fold into 8-bit
	movq	%rax, %rcx
	shrq	$8, %rcx
	addq	%rcx, %rax
	andq	$0xFF, %rax

	movq	%rax, (%r14)
	addq	$8, %r13
	addq	$8, %r14
	subq	$1, %r8
	jne	.scalar_loop

.done:
	vzeroupper

	# Restore callee-saved registers
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx

	ret

	.section .note.GNU-stack,"",@progbits
