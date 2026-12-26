	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	xorl	%eax, %eax              # i = 0
	movq	%rdi, %r8
	andq	$-4, %r8                # m = n rounded down to a multiple of 4

	vpxor	%ymm2, %ymm2, %ymm2     # zero vector
	vpxor	%ymm3, %ymm3, %ymm3     # broadcast running carry = 0

.Lvector_loop:
	cmpq	%r8, %rax
	jge	.Lvector_done

	vmovdqu	(%rsi,%rax,8), %ymm0    # [a0, a1, a2, a3]

	# Form [0, a0, a1, a2].
	vpermq	$0x90, %ymm0, %ymm1
	vpblendd $0x03, %ymm2, %ymm1, %ymm1
	vpaddq	%ymm1, %ymm0, %ymm0

	# Form [0, 0, updated_lane0, updated_lane1].
	vpermq	$0x40, %ymm0, %ymm1
	vpblendd $0x0f, %ymm2, %ymm1, %ymm1
	vpaddq	%ymm1, %ymm0, %ymm0     # local inclusive prefix sums

	vpaddq	%ymm3, %ymm0, %ymm0     # include preceding carry
	vmovdqu	%ymm0, (%rdx,%rax,8)
	vpermq	$0xff, %ymm0, %ymm3     # broadcast new carry from lane 3

	addq	$4, %rax
	jmp	.Lvector_loop

.Lvector_done:
	vmovq	%xmm3, %rcx             # scalar running sum

.Lscalar_loop:
	cmpq	%rdi, %rax
	jge	.Ldone

	movq	(%rsi,%rax,8), %r9
	addq	%rcx, %r9
	movq	%r9, %rcx
	movq	%rcx, (%rdx,%rax,8)

	incq	%rax
	jmp	.Lscalar_loop

.Ldone:
	vzeroupper
	ret
	.size	prefix_sum, .-prefix_sum

	.section	.note.GNU-stack,"",@progbits
