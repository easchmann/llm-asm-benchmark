	.section .text
	.globl trmm
	.type trmm, @function

trmm:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11

	movq	%rdi, %r12		# r12 = m
	movq	%rsi, %r13		# r13 = n
	movq	%rcx, %r14		# r14 = A
	movq	%r8,	%r15		# r15 = B

	# rbp = m * 8 (stride for A rows)
	movq	%r12, %rbp
	shlq	$3, %rbp

	# r10 = n * 8 (stride for B rows)
	movq	%r13, %r10
	shlq	$3, %r10

	# Broadcast alpha from xmm0 to ymm0
	vbroadcastsd	%xmm0, %ymm0

	# i = 0
	xorq	%rdi, %rdi

.Louter:
	cmpq	%r12, %rdi
	jge	.Ldone

	# r9 = B + i * n * 8
	movq	%rdi, %rax
	imulq	%r10, %rax
	addq	%r15, %rax		# rax = B_i base

	# j = 0
	xorq	%rsi, %rsi

.Ljvec:
	# Check if 4 more elements can be processed
	cmpq	%r13, %rsi
	jge	.Ljtail

	# Process 4 doubles at B[i][rsi .. rsi+3]
	# rax = B[i][rsi]
	movq	%rsi, %rax
	shlq	$3, %rax
	addq	%rax, %r9		# rax = B_i_base + rsi*8 (but r9 is B_i_base, so we need to add rsi*8 to r9? No, r9 is fixed for this i)
	# Actually, r9 is B_i_base. We need B_i_base + rsi*8.
	# Let's use r11 for B[i][j] pointer
	movq	%r9, %r11
	movq	%rsi, %rax
	shlq	$3, %rax
	addq	%rax, %r11		# r11 = B[i][rsi]

	# Load accumulator
	vmovupd	(%r11), %ymm2

	# k = i + 1
	movq	%rdi, %rbx
	incq	%rbx

	# If k >= m, skip k loop
	cmpq	%r12, %rbx
	jge	.Lalpha_store

	# A_ptr for k=i+1: A + (i+1)*m*8 + i*8
	movq	%rbx, %rax
	imulq	%rbp, %rax		# rax = k * m * 8
	addq	%r14, %rax		# rax = A + k*m*8
	movq	%rdi, %rcx
	shlq	$3, %rcx
	addq	%rcx, %rax		# rax = A[k][i]
	movq	%rax, %r9		# r9 = A_ptr

	# B_ptr for k=i+1, j=rsi: B + (i+1)*n*8 + rsi*8
	movq	%rbx, %rax
	imulq	%r10, %rax		# rax = k * n * 8
	addq	%r15, %rax		# rax = B + k*n*8
	movq	%rsi, %rcx
	shlq	$3, %rcx
	addq	%rcx, %rax		# rax = B[k][j]
	movq	%rax, %r8		# r8 = B_ptr

.Lkloop:
	# Check k < m
	cmpq	%r12, %rbx
	jge	.Lalpha_store

	# Load A[k][i]
	movsd	(%r9), %xmm3
	vbroadcastsd	%xmm3, %ymm3

	# Load B[k][j..j+3]
	vmovupd	(%r8), %ymm1

	# acc += A_scalar * B_vec
	vmulpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm2, %ymm2

	# Advance pointers and k
	addq	%rbp, %r9		# A_ptr += m*8
	addq	%r10, %r8		# B_ptr += n*8
	incq	%rbx

	jmp	.Lkloop

.Lalpha_store:
	# Multiply by alpha and store
	vmulpd	%ymm0, %ymm2, %ymm2
	vmovupd	%ymm2, (%r11)

	# Next j block
	addq	$4, %rsi
	jmp	.Ljvec

.Ljtail:
	# Scalar tail for remaining elements
.Ljtail_start:
	cmpq	%r13, %rsi
	jge	.Lnext_i

	# Process B[i][rsi]
	movq	%r9, %r11
	movq	%rsi, %rax
	shlq	$3, %rax
	addq	%rax, %r11		# r11 = B[i][rsi]

	# Load acc
	movsd	(%r11), %xmm2

	# k = i + 1
	movq	%rdi, %rbx
	incq	%rbx
	cmpq	%r12, %rbx
	jge	.Ltail_alpha_store

	# A_ptr
	movq	%rbx, %rax
	imulq	%rbp, %rax
	addq	%r14, %rax
	movq	%rdi, %rcx
	shlq	$3, %rcx
	addq	%rcx, %rax
	movq	%rax, %r9		# A_ptr

	# B_ptr
	movq	%rbx, %rax
	imulq	%r10, %rax
	addq	%r15, %rax
	movq	%rsi, %rcx
	shlq	$3, %rcx
	addq	%rcx, %rax
	movq	%rax, %r8		# B_ptr

.Ltail_kloop:
	cmpq	%r12, %rbx
	jge	.Ltail_alpha_store

	movsd	(%r9), %xmm3
	movsd	(%r8), %xmm1
	mulsd	%xmm3, %xmm1
	addsd	%xmm1, %xmm2

	addq	%rbp, %r9
	addq	%r10, %r8
	incq	%rbx
	jmp	.Ltail_kloop

.Ltail_alpha_store:
	mulsd	%xmm0, %xmm2
	movsd	%xmm2, (%r11)

	addq	$1, %rsi
	jmp	.Ljtail_start

.Lnext_i:
	addq	$1, %rdi
	jmp	.Louter

.Ldone:
	popq	%r11
	popq	%r10
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size trmm, .-trmm
