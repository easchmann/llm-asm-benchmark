	.text
	.globl mvt
	.type mvt, @function

mvt:
	# Arguments:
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

	# r16 = i (row index)
	movq	$0, %r16

	# r17 = pointer to current row of A
	movq	%r10, %r17

	# r18 = 8 * n (row stride in bytes)
	movq	%rdi, %r18
	imulq	$8, %r18

.Louter_loop:
	# i = r16
	# if i >= n, exit
	cmpq	%r12, %r16
	jge		.Ldone

	# Clear accumulator for dot product with y_1
	vxorps	%ymm0, %ymm0, %ymm0

	# Load y_2[i] and broadcast
	movq	%r11, %rax
	shlq	$3, %rax
	leaq	(%r11, %rax), %rax
	vmovsd	(%rax), %xmm1
	vbroadcastsd	%xmm1, %ymm1

	# j = 0
	movq	$0, %r19

	# Vector part: j from 0 while j < rax (n & -4), step 4
	movq	%rax, %r20
	jl		.Lskip_vec

.Lvec_loop:
	# row_ptr = r17 + 8*j
	# j * 8
	movq	%r19, %rax
	shlq	$3, %rax
	leaq	(%r17, %rax), %rax

	# Load A[i][j..j+3]
	vmovupd	(%rax), %ymm2

	# Load y_1[j..j+3]
	movq	%r19, %rcx
	shlq	$3, %rcx
	leaq	(%r15, %rcx), %rcx
	vmovupd	(%rcx), %ymm3

	# ymm0 += ymm2 * ymm3
	vmulpd	%ymm2, %ymm3, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	# Load A[i][j..j+3] (already in ymm2)
	# x2[j..j+3] += ymm2 * ymm1
	vmulpd	%ymm2, %ymm1, %ymm4

	# x2 pointer
	movq	%r19, %rcx
	shlq	$3, %rcx
	leaq	(%r14, %rcx), %rcx
	vmovupd	(%rcx), %ymm5
	vaddpd	%ymm4, %ymm5, %ymm5
	vmovupd	%ymm5, (%rcx)

	# j += 4
	addq	$4, %r19
	cmpq	%r20, %r19
	jl		.Lvec_loop

	jmp		.Lvec_done

.Lskip_vec:
	movq	$0, %r19

.Lvec_done:
	# Now handle tail: j from r19 to n-1 (scalar)
	# But also if n < 4, r19 = 0 and we need to handle all
	# Actually, let's just do scalar for j from r19 to n-1
	# If n < 4, rax = 0, so we skip vector, r19 = 0

	# Scalar tail
	jmp		.Lscalar_tail

.Lscalar_tail:
	cmpq	%r12, %r19
	jge		.Lscalar_done

	# Compute offset = 8 * j
	movq	%r19, %rax
	shlq	$3, %rax
	leaq	(%r17, %rax), %rax		# &A[i][j]

	# Load A[i][j]
	vmovsd	(%rax), %xmm2

	# Load y_1[j]
	movq	%r19, %rcx
	shlq	$3, %rcx
	leaq	(%r15, %rcx), %rcx
	vmovsd	(%rcx), %xmm3

	# Multiply
	vmulpd	%xmm2, %xmm3, %xmm4

	# Add to x1[i]
	# x1 pointer = r13 + 8*i
	movq	%r16, %rax
	shlq	$3, %rax
	leaq	(%r13, %rax), %rax
	vaddsd	%xmm4, (%rax), %xmm4
	vmovsd	%xmm4, (%rax)

	# x2[j] += A[i][j] * y_2[i]
	# ymm1 has y_2[i] broadcast, use xmm1 which has y_2[i]
	vmulpd	%xmm2, %xmm1, %xmm4

	# x2 pointer
	movq	%r19, %rcx
	shlq	$3, %rcx
	leaq	(%r14, %rcx), %rcx
	vaddsd	%xmm4, (%rcx), %xmm4
	vmovsd	%xmm4, (%rcx)

	# j += 1
	addq	$1, %r19
	jmp		.Lscalar_tail

.Lscalar_done:
	# Advance to next row
	addq	%r18, %r17
	addq	$1, %r16
	jmp		.Louter_loop

.Ldone:
	vzeroupper
	ret

	.size mvt, .-mvt
