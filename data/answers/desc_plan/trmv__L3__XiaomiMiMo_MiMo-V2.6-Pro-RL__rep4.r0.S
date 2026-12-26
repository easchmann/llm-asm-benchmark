	.text
	.globl	trmv
	.type	trmv, @function
	.p2align 4
trmv:
	# System V arguments: rdi = n, rsi = L, rdx = x, rcx = y
	# Result: y[i] = sum_{j=0..i} L[i,j] * x[j],  i = 0 .. n-1
	#
	# Register roles (only caller-saved registers are used):
	#   rdi  = n                (constant)
	#   rsi  = &L[i,0]          (advanced by n*8 each row)
	#   rdx  = &x[0]            (constant)
	#   rcx  = len = i+1        (also outer counter, runs 1..n)
	#   rax  = &y[i]            (advanced by 8 each row)
	#   r8   = running pointer into the current L row
	#   r9   = running pointer into x
	#   r10  = len >> 3         (number of 8-double blocks)
	#   r11  = len & 3          (number of scalar tail elements)
	# Vector:
	#   ymm0, ymm1 = two 4-lane accumulators
	#   xmm8       = scalar tail accumulator
	#   ymm2..ymm5 / xmm1..xmm3 = scratch

	testq	%rdi, %rdi
	jle	.Ldone			# guard for n <= 0 (n >= 1 per spec)

	movq	%rcx, %rax		# rax = yptr = &y[i]
	movq	$1, %rcx		# rcx = len = i+1 = 1

.Lrow:
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%xmm8, %xmm8, %xmm8

	movq	%rsi, %r8		# r8 = &L[i,0]
	movq	%rdx, %r9		# r9 = &x[0]

	movq	%rcx, %r10
	shrq	$3, %r10		# r10 = number of 8-double blocks
	je	.Lno8

	.p2align 4
.L8loop:
	vmovupd	(%r8), %ymm2
	vmovupd	(%r9), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	vmovupd	32(%r8), %ymm4
	vmovupd	32(%r9), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1

	addq	$64, %r8
	addq	$64, %r9
	decq	%r10
	jnz	.L8loop
.Lno8:

	testq	$4, %rcx		# is there one more 4-double chunk?
	jz	.Lno4
	vmovupd	(%r8), %ymm2
	vmovupd	(%r9), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$32, %r8
	addq	$32, %r9
.Lno4:

	movq	%rcx, %r11
	andq	$3, %r11		# scalar tail length = 0..3
	jz	.Lnoscalar
.Lscalarloop:
	vmovsd	(%r8), %xmm2
	vmovsd	(%r9), %xmm3
	vmulsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm8, %xmm8
	addq	$8, %r8
	addq	$8, %r9
	decq	%r11
	jnz	.Lscalarloop
.Lnoscalar:

	# horizontal reduction of the two vector accumulators
	vaddpd	%ymm1, %ymm0, %ymm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	# xmm0 = [s0+s2, s1+s3]
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0	# low lane = full vector sum
	vaddsd	%xmm8, %xmm0, %xmm0	# add scalar tail sum

	vmovsd	%xmm0, (%rax)		# y[i] = result

	incq	%rcx			# len = (i+1)+1 for the next row
	leaq	(%rsi,%rdi,8), %rsi	# rsi = &L[i+1,0]  (row stride = n*8)
	addq	$8, %rax		# yptr = &y[i+1]

	cmpq	%rdi, %rcx
	jbe	.Lrow			# continue while rcx <= n

.Ldone:
	vzeroupper
	ret
	.size	trmv, .-trmv

	.section .note.GNU-stack,"",@progbits
