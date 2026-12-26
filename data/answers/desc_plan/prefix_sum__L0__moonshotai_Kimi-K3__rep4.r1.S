	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	movq	%rdi, %r8
	andq	$-4, %r8		# r8 = n & -4: vector-loop element bound
	vpxor	%xmm3, %xmm3, %xmm3	# ymm3 = carry vector (all zero = initial s)
	xorl	%ecx, %ecx		# rcx = element index i
	cmpq	%r8, %rcx
	jae	.Ltail_setup

	.p2align 4
.Lvec:
	# ymm0 = a[i..i+3] = [x0, x1 | x2, x3]
	vmovdqu	(%rsi,%rcx,8), %ymm0
	# ymm1 = ymm0 << 8 bytes within each 128-bit lane = [0, x0 | 0, x2]
	vpslldq	$8, %ymm0, %ymm1
	# ymm0 = [x0, x0+x1 | x2, x2+x3];  let t = x0+x1
	vpaddq	%ymm1, %ymm0, %ymm0
	# ymm1 = broadcast qword 1 to all lanes = [t, t, t, t]
	vpermq	$0x55, %ymm0, %ymm1
	# ymm1 = [0, 0, t, t]  (zero low half, copy src1 high half to... it stays high)
	vperm2i128	$0x18, %ymm1, %ymm1, %ymm1
	# ymm0 = full in-block inclusive prefix [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3]
	vpaddq	%ymm1, %ymm0, %ymm0
	# add running carry to all lanes; lane 3 becomes the new total
	vpaddq	%ymm3, %ymm0, %ymm0
	# out[i..i+3] = prefix + carry
	vmovdqu	%ymm0, (%rdx,%rcx,8)
	# ymm3 = broadcast of ymm0 lane 3 -> new carry for next block
	vpermq	$0xff, %ymm0, %ymm3
	addq	$4, %rcx
	cmpq	%r8, %rcx
	jb	.Lvec

.Ltail_setup:
	vmovq	%xmm3, %rax		# s = running total (0 if vector loop skipped)
	cmpq	%rdi, %rcx
	jae	.Ldone
.Ltail:
	addq	(%rsi,%rcx,8), %rax
	movq	%rax, (%rdx,%rcx,8)
	incq	%rcx
	cmpq	%rdi, %rcx
	jb	.Ltail
.Ldone:
	vzeroupper
	ret
	.size	prefix_sum, .-prefix_sum
	.section .note.GNU-stack,"",@progbits
