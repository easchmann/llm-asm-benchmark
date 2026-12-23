	.globl mvt
	.text

mvt:
	# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
	xorq	%r11, %r11		# r11 = i = 0

.Louter:
	# Load y_2[i] and broadcast
	movsd	(%r8,%r11,8), %xmm4
	vbroadcastsd %xmm4, %ymm4

	# Zero dot product accumulator
	vpxor	%ymm3, %ymm3, %ymm3
	# Zero tail scalar accumulator
	vpxor	%xmm5, %xmm5, %xmm5

	# Inner loop setup
	movq	%rdi, %r10		# r10 = remaining elements
	xorq	%rax, %rax		# rax = byte offset within row

.Linner:
	cmpq	$8, %r10
	jb	.Ltail

	# Load 8 doubles from A (r9 walks through matrix)
	vmovupd	(%r9), %ymm0
	# Load 8 doubles from y_1
	vmovupd	(%rcx,%rax), %ymm1
	# Dot product partial: accumulate A_row * y_1
	vmulpd	%ymm1, %ymm0, %ymm2
	vaddpd	%ymm2, %ymm3, %ymm3
	# Scale row by y_2[i] and add to x2
	vmulpd	%ymm4, %ymm0, %ymm2
	vmovupd	(%rdx,%rax), %ymm1
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%rdx,%rax)

	addq	$64, %rax
	addq	$64, %r9
	subq	$8, %r10
	jmp	.Linner

.Ltail:
	testq	%r10, %r10
	jz	.Lreduce

.Ltail_loop:
	# a = A current element
	movsd	(%r9), %xmm0
	# dot += a * y_1[j]
	movsd	(%rcx,%rax), %xmm1
	mulsd	%xmm1, %xmm0
	addsd	%xmm0, %xmm5
	# x2[j] += a * y_2[i]
	movsd	(%r9), %xmm6
	mulsd	%xmm4, %xmm6
	movsd	(%rdx,%rax), %xmm1
	addsd	%xmm6, %xmm1
	movsd	%xmm1, (%rdx,%rax)

	addq	$8, %rax
	addq	$8, %r9
	decq	%r10
	jnz	.Ltail_loop

.Lreduce:
	# Horizontal sum of ymm3 (8 doubles -> scalar)
	vextracti128 $1, %ymm3, %xmm0	# xmm0 = [a4,a5,a6,a7]
	vaddpd	%xmm0, %xmm3, %xmm0	# xmm0 = [b0,b1,b2,b3]
	vpermilpd $0x4E, %xmm0, %xmm1	# xmm1 = [b2,b3,b0,b1]
	vaddpd	%xmm0, %xmm1, %xmm0	# xmm0 = [b0+b2, b1+b3, ...]
	movhlps	%xmm0, %xmm1		# xmm1 low = b1+b3
	addsd	%xmm0, %xmm1		# xmm1 low = (b0+b2)+(b1+b3) = total

	# Add tail contribution
	addsd	%xmm5, %xmm1

	# x1[i] += dot product
	movsd	(%rsi,%r11,8), %xmm0
	addsd	%xmm1, %xmm0
	movsd	%xmm0, (%rsi,%r11,8)

	# Next row
	incq	%r11
	cmpq	%rdi, %r11
	jl	.Louter

	ret
