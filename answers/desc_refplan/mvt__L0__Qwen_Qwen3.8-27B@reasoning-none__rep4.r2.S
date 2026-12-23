	.text
	.globl mvt
	.type mvt, @function

mvt:
	# Arguments (System V):
	# rdi = n
	# rsi = x1
	# rdx = x2
	# rcx = y_1
	# r8  = y_2
	# r9  = A

	movq	%rdi, %r12		# save n in r12
	movq	%rsi, %r13		# x1 in r13
	movq	%rdx, %r14		# x2 in r14
	movq	%rcx, %r15		# y_1 in r15
	movq	%r8, %r11		# y_2 in r11
	movq	%r9, %r10		# A in r10

	# rax = n & -4 (multiple of 4, <= n)
	movq	%rdi, %rax
	andq	$-4, %rax
	movq	%rax, %r16		# r16 = vector count limit (n & -4)

	# r18 = i (row index)
	movq	$0, %r18

	# r19 = pointer to current row of A
	movq	%r10, %r19

	# r20 = 8 * n (row stride in bytes)
	movq	%r12, %r20
	imulq	$8, %r20

.Louter_loop:
	# i = r18
	# if i >= n, exit
	cmpq	%r12, %r18
	jge		.Ldone

	# Clear accumulator for dot product with y_1
	vxorps	%ymm0, %ymm0, %ymm0

	# Load y_2[i] and broadcast
	# offset = 8 * i
	movq	%r18, %r21
	shlq	$3, %r21
	leaq	(%r11, %r21), %r21
	vmovsd	(%r21), %xmm1
	vbroadcastsd	%xmm1, %ymm1

	# j = 0
	movq	$0, %r22

	# Vector part: j from 0 while j < r16 (n & -4), step 4
	cmpq	%r16, %r22
	jge		.Lvec_done

.Lvec_loop:
	# row_ptr = r19 + 8*j
	# j * 8
	movq	%r22, %r21
	shlq	$3, %r21
	leaq	(%r19, %r21), %r21

	# Load A[i][j..j+3]
	vmovupd	(%r21), %ymm2

	# Load y_1[j..j+3]
	movq	%r22, %r21
	shlq	$3, %r21
	leaq	(%r15, %r21), %r21
	vmovupd	(%r21), %ymm3

	# ymm0 += ymm2 * ymm3
	vmulpd	%ymm2, %ymm3, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	# x2[j..j+3] += ymm2 * ymm1
	vmulpd	%ymm2, %ymm1, %ymm4

	# x2 pointer
	movq	%r22, %r21
	shlq	$3, %r21
	leaq	(%r14, %r21), %r21
	vmovupd	(%r21), %ymm5
	vaddpd	%ymm4, %ymm5, %ymm5
	vmovupd	%ymm5, (%r21)

	# j += 4
	addq	$4, %r22
	cmpq	%r16, %r22
	jl		.Lvec_loop

.Lvec_done:
	# Scalar tail: j from r22 to n-1
	cmpq	%r12, %r22
	jge		.Lscalar_done

.Lscalar_tail:
	# Compute offset = 8 * j
	movq	%r22, %r21
	shlq	$3, %r21
	leaq	(%r19, %r21), %r21		# &A[i][j]

	# Load A[i][j]
	vmovsd	(%r21), %xmm2

	# Load y_1[j]
	movq	%r22, %r21
	shlq	$3, %r21
	leaq	(%r15, %r21), %r21
	vmovsd	(%r21), %xmm3

	# Multiply: A[i][j] * y_1[j]
	vmulpd	%xmm2, %xmm3, %xmm4

	# Add to x1[i]
	# x1 pointer = r13 + 8*i
	movq	%r18, %r21
	shlq	$3, %r21
	leaq	(%r13, %r21), %r21
	vaddsd	%xmm4, (%r21), %xmm4
	vmovsd	%xmm4, (%r21)

	# x2[j] += A[i][j] * y_2[i]
	# ymm1 has y_2[i] broadcast, use xmm1 which has y_2[i]
	vmulpd	%xmm2, %xmm1, %xmm4

	# x2 pointer
	movq	%r22, %r21
	shlq	$3, %r21
	leaq	(%r14, %r21), %r21
	vaddsd	%xmm4, (%r21), %xmm4
	vmovsd	%xmm4, (%r21)

	# j += 1
	addq	$1, %r22
	cmpq	%r12, %r22
	jl		.Lscalar_tail

.Lscalar_done:
	# Advance to next row
	addq	%r20, %r19
	addq	$1, %r18
	jmp		.Louter_loop

.Ldone:
	vzeroupper
	ret

	.size mvt, .-mvt
