	.globl mvt
	.text

mvt:
	pushq	%rbx
	pushq	%r12

	# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
	movq	%rdx, %rbx		# rbx = x2 (saved for inner loop reset)
	movq	%rcx, %r12		# r12 = y_1 (saved for inner loop reset)
	xorq	%r11, %r11		# i = 0
	movq	%r9, %r10		# r10 = A (running row pointer)

.Louter:
	vbroadcastsd (%r8, %r11, 8), %ymm4	# ymm4 = y_2[i] broadcast

	vpxor	%ymm2, %ymm2, %ymm2		# zero AVX dot-product accumulator
	vpxor	%xmm6, %xmm6, %xmm6		# zero tail dot-product accumulator

	movq	%r12, %rax		# rax = y_1 pointer
	movq	%rbx, %rcx		# rcx = x2 pointer
	movq	%r10, %rdx		# rdx = A row pointer
	movq	%rdi, %r9		# r9 = n (inner loop count)

.Linner:
	cmpq	$8, %r9
	jb	.Ltail

	vmovupd	(%rdx), %ymm0		# A[i, j..j+7]
	vmovupd	(%rax), %ymm1		# y_1[j..j+7]
	vmulpd	%ymm1, %ymm0, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2		# accumulate dot product

	vmulpd	%ymm4, %ymm0, %ymm3		# A[i,j]*y_2[i]
	vmovupd	(%rcx), %ymm1		# x2[j..j+7]
	vaddpd	%ymm3, %ymm1, %ymm1
	vmovupd	%ymm1, (%rcx)		# store back

	addq	$64, %rdx
	addq	$64, %rax
	addq	$64, %rcx
	subq	$8, %r9
	jmp	.Linner

.Ltail:
	testq	%r9, %r9
	jz	.Lreduce

.Ltail_loop:
	movsd	(%rdx), %xmm0
	movsd	(%rax), %xmm1
	mulsd	%xmm1, %xmm0
	addsd	%xmm0, %xmm6		# accumulate scalar dot product

	movsd	(%rdx), %xmm0
	mulsd	%xmm4, %xmm0		# A[i,j]*y_2[i]
	movsd	(%rcx), %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, (%rcx)

	addq	$8, %rdx
	addq	$8, %rax
	addq	$8, %rcx
	decq	%r9
	jnz	.Ltail_loop

.Lreduce:
	# Horizontal sum of ymm2 (8 doubles) -> scalar in xmm2
	vextracti128 $1, %ymm2, %xmm1		# xmm1 = upper 4
	vaddpd	%xmm1, %xmm2, %xmm2		# xmm2 = [s0+s4, s1+s5, s2+s6, s3+s7]
	movhlps	%xmm2, %xmm1		# xmm1 = [s2+s6, s3+s7, ...]
	addpd	%xmm1, %xmm2		# xmm2 = [(s0+s4)+(s2+s6), (s1+s5)+(s3+s7), ...]
	shufpd	$1, %xmm2, %xmm1		# xmm1[0] = xmm2[1]
	addsd	%xmm1, %xmm2		# xmm2[0] = full sum of 8
	addsd	%xmm6, %xmm2		# add tail contribution
	movsd	(%rsi, %r11, 8), %xmm1
	addsd	%xmm2, %xmm1
	movsd	%xmm1, (%rsi, %r11, 8)	# x1[i] += dot product

	# Advance to next row
	leaq	(%r10, %rdi, 8), %r10	# r10 += n*8
	incq	%r11
	cmpq	%rdi, %r11
	jl	.Louter

	popq	%r12
	popq	%rbx
	ret
