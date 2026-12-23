	.text
	.globl	prefix_sum
	.type	prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
#   rdi = n, rsi = a, rdx = out

prefix_sum:
	testq	%rdi, %rdi
	jle	.Ldone

	xorl	%eax, %eax		# running sum s = 0
	xorl	%ecx, %ecx		# i = 0

	movq	%rdi, %r8
	andq	$-4, %r8		# r8 = n rounded down to multiple of 4
	testq	%r8, %r8
	je	.Ltail

	vpxor	%xmm3, %xmm3, %xmm3	# zero register

.Lvec:
	vmovdqu	(%rsi,%rcx,8), %ymm0	# [x0,x1,x2,x3]

	# --- shift up by 1 qword: want [0, x0, x1, x2] ---
	vpermq	$0x90, %ymm0, %ymm1	# $0b10_01_00_00 -> [x0, x0, x1, x2]
	vpblendd $0x03, %ymm3, %ymm1, %ymm1	# zero lowest qword -> [0, x0, x1, x2]
	vpaddq	%ymm1, %ymm0, %ymm0	# [x0, x0+x1, x1+x2, x2+x3]

	# --- shift up by 2 qwords: want [0, 0, y0, y1] ---
	vpermq	$0x40, %ymm0, %ymm1	# $0b01_00_00_00 -> [y0, y0, y0, y1]
	vpblendd $0x0F, %ymm3, %ymm1, %ymm1	# zero low two qwords -> [0,0, y0, y1]
	vpaddq	%ymm1, %ymm0, %ymm0	# full prefix sums within block

	# --- add running sum broadcast ---
	vmovq	%rax, %xmm2
	vpbroadcastq	%xmm2, %ymm2
	vpaddq	%ymm2, %ymm0, %ymm0

	vmovdqu	%ymm0, (%rdx,%rcx,8)

	# new running sum = last (highest) element
	vextracti128	$1, %ymm0, %xmm1
	vpextrq	$1, %xmm1, %rax

	addq	$4, %rcx
	cmpq	%r8, %rcx
	jb	.Lvec

	vzeroupper

.Ltail:
	cmpq	%rdi, %rcx
	jae	.Ldone
.Ltailloop:
	addq	(%rsi,%rcx,8), %rax
	movq	%rax, (%rdx,%rcx,8)
	incq	%rcx
	cmpq	%rdi, %rcx
	jb	.Ltailloop

.Ldone:
	ret

	.size	prefix_sum, .-prefix_sum
	.section	.note.GNU-stack,"",@progbits
