	.text
	.globl mm2
	.type mm2, @function

mm2:
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r10
	pushq %r11
	movq %rsp, %rbp
	subq $16, %rsp

	# Save arguments
	movq %rdi, %r10      # ni
	movq %rsi, %r11      # nj
	movq %rdx, %r12      # nk
	movq %rcx, %r13      # nl
	movsd %xmm0, -8(%rbp)   # alpha
	movsd %xmm1, -16(%rbp)  # beta

	# Pointers from stack
	movq 64(%rbp), %r14  # tmp
	movq 72(%rbp), %r15  # A
	movq 80(%rbp), %rbx  # B
	movq 88(%rbp), %r8   # C
	movq 96(%rbp), %r9   # D

	# Part 1: tmp = alpha * A * B
	# for i in 0..ni
	#   for j in 0..nj
	#     tmp[i*nj+j] = sum_{k} alpha * A[i*nk+k] * B[k*nj+j]
	movq $0, %rax
.Lp1_i:
	cmpq %r10, %rax
	jge .Lp1_done
	movq $0, %rcx
.Lp1_j:
	cmpq %r11, %rcx
	jge .Lp1_done_j

	# Compute pointer to A[i*nk]
	movq %rax, %r11
	imulq %r12, %r11
	sall $3, %r11
	leaq (%r15, %r11), %r11    # r11 = &A[i*nk]

	# Load alpha
	movsd -8(%rbp), %xmm0

	movq $0, %rdi
.Lp1_k:
	cmpq %r12, %rdi
	jge .Lp1_done_k

	# Load A[i*nk+k]
	movsd (%r11, %rdi, 8), %xmm2

	# Compute index for B[k*nj+j]: k*nj+j, then *8 for byte offset
	movq %rdi, %rax
	imulq %r11, %rax
	addq %rcx, %rax
	sall $3, %rax

	# Load B[k*nj+j]
	movsd (%rbx, %rax), %xmm3

	# Multiply A*B
	mulsd %xmm2, %xmm3
	# Multiply by alpha
	mulsd %xmm0, %xmm3
	# Accumulate
	addsd %xmm3, %xmm4

	incl %rdi
	jmp .Lp1_k
.Lp1_done_k:

	# Store tmp[i*nj+j]
	movq %rax, %rdi
	imulq %r11, %rdi
	addq %rcx, %rdi
	sall $3, %rdi
	movsd %xmm4, (%r14, %rdi)

	incl %rcx
	jmp .Lp1_j
.Lp1_done_j:
	incl %rax
	jmp .Lp1_i
.Lp1_done:

	# Part 2: D = beta*D + tmp * C
	# for i in 0..ni
	#   for j in 0..nl
	#     D[i*nl+j] *= beta
	#     D[i*nl+j] += sum_{k} tmp[i*nj+k] * C[k*nl+j]
	movq $0, %rax
.Lp2_i:
	cmpq %r10, %rax
	jge .Lp2_done
	movq $0, %rcx
.Lp2_j:
	cmpq %r13, %rcx
	jge .Lp2_done_j

	# Compute byte offset for D[i*nl+j]
	movq %rax, %rdi
	imulq %r13, %rdi
	addq %rcx, %rdi
	sall $3, %rdi
	leaq (%r9, %rdi), %rdi

	# Load D and multiply by beta
	movsd (%rdi), %xmm0
	movsd -16(%rbp), %xmm1
	mulsd %xmm1, %xmm0

	# Compute pointer to tmp[i*nj]
	movq %rax, %rax
	imulq %r11, %rax
	sall $3, %rax
	leaq (%r14, %rax), %r11

	# Compute pointer to C[0*nl+j]
	leaq (%r8, %rcx, 8), %r12

	movq $0, %r13
.Lp2_k:
	cmpq %r11, %r13
	jge .Lp2_done_k

	# Load tmp[i*nj+k]
	movsd (%r11, %r13, 8), %xmm2

	# Compute index for C[k*nl+j]
	movq %r13, %rax
	imulq %r13, %rax
	addq %rcx, %rax
	sall $3, %rax

	# Load C[k*nl+j]
	movsd (%r8, %rax), %xmm3

	# Multiply and accumulate
	mulsd %xmm2, %xmm3
	addsd %xmm3, %xmm0

	incl %r13
	jmp .Lp2_k
.Lp2_done_k:

	movsd %xmm0, (%rdi)
	incl %rcx
	jmp .Lp2_j
.Lp2_done_j:
	incl %rax
	jmp .Lp2_i
.Lp2_done:
	leave
	ret
	.size mm2, .-mm2
