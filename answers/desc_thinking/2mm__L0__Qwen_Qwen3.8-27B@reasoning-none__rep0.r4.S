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
	subq $32, %rsp

	# Save arguments to stack
	# rdi=ni, rsi=nj, rdx=nk, rcx=nl
	# xmm0=alpha, xmm1=beta
	# r8=tmp, r9=A, r10=B, r11=C, r12=D

	movsd %xmm0, -8(%rbp)    # alpha
	movsd %xmm1, -16(%rbp)   # beta
	movq %rdi, -24(%rbp)     # ni
	movq %rsi, -32(%rbp)     # nj
	movq %rdx, -40(%rbp)     # nk
	movq %rcx, -48(%rbp)     # nl
	movq %r8, -56(%rbp)      # tmp
	movq %r9, -64(%rbp)      # A
	movq %r10, -72(%rbp)     # B
	movq %r11, -80(%rbp)     # C
	movq %r12, -88(%rbp)     # D

	# Load sizes into convenient registers
	movq -24(%rbp), %r10     # ni
	movq -32(%rbp), %r11     # nj
	movq -40(%rbp), %r12     # nk
	movq -48(%rbp), %r13     # nl
	movq -56(%rbp), %r14     # tmp
	movq -64(%rbp), %r15     # A
	movq -72(%rbp), %rbx     # B
	movq -80(%rbp), %r8      # C
	movq -88(%rbp), %r9      # D

	# Part 1: tmp = alpha * A * B
	# for i in 0..ni-1
	#   for j in 0..nj-1
	#     tmp[i*nj+j] = sum_{k=0}^{nk-1} alpha * A[i*nk+k] * B[k*nj+j]
	movq $0, %rax            # i
.Lp1_i:
	cmpq %r10, %rax
	jge .Lp1_done
	movq $0, %rcx            # j
.Lp1_j:
	cmpq %r11, %rcx
	jge .Lp1_done_j

	# Compute pointer to A[i*nk]
	movq %rax, %rdi
	imulq %r12, %rdi         # i * nk
	leaq (%r15, %rdi, 8), %r11   # r11 = &A[i*nk]

	# Load alpha
	movsd -8(%rbp), %xmm0

	# Initialize accumulator
	movsd $0.0, %xmm4

	movq $0, %rdi            # k
.Lp1_k:
	cmpq %r12, %rdi
	jge .Lp1_done_k

	# Load A[i*nk+k]
	movsd (%r11, %rdi, 8), %xmm2

	# Compute index for B[k*nj+j]: k*nj+j, then *8 for byte offset
	movq %rdi, %rax
	imulq %r11, %rax         # k * nj
	addq %rcx, %rax          # k * nj + j

	# Load B[k*nj+j]
	movsd (%rbx, %rax, 8), %xmm3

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
	imulq %r11, %rdi         # i * nj
	addq %rcx, %rdi          # i * nj + j
	movsd %xmm4, (%r14, %rdi, 8)

	incl %rcx
	jmp .Lp1_j
.Lp1_done_j:
	incl %rax
	jmp .Lp1_i
.Lp1_done:

	# Part 2: D = beta*D + tmp * C
	# for i in 0..ni-1
	#   for j in 0..nl-1
	#     D[i*nl+j] *= beta
	#     D[i*nl+j] += sum_{k=0}^{nj-1} tmp[i*nj+k] * C[k*nl+j]
	movq $0, %rax            # i
.Lp2_i:
	cmpq %r10, %rax
	jge .Lp2_done
	movq $0, %rcx            # j
.Lp2_j:
	cmpq %r13, %rcx
	jge .Lp2_done_j

	# Compute pointer to D[i*nl+j]
	movq %rax, %rdi
	imulq %r13, %rdi         # i * nl
	addq %rcx, %rdi          # i * nl + j
	leaq (%r9, %rdi, 8), %rdi

	# Load D and multiply by beta
	movsd (%rdi), %xmm0
	movsd -16(%rbp), %xmm1
	mulsd %xmm1, %xmm0

	# Compute pointer to tmp[i*nj]
	movq %rax, %rax
	imulq %r11, %rax         # i * nj
	leaq (%r14, %rax, 8), %r11

	# Compute pointer to C[0*nl+j] = C[j]
	leaq (%r8, %rcx, 8), %r12

	movq $0, %r13            # k
.Lp2_k:
	cmpq %r11, %r13
	jge .Lp2_done_k

	# Load tmp[i*nj+k]
	movsd (%r11, %r13, 8), %xmm2

	# Compute index for C[k*nl+j]
	movq %r13, %rax
	imulq %r13, %rax         # k * nl
	addq %rcx, %rax          # k * nl + j

	# Load C[k*nl+j]
	movsd (%r8, %rax, 8), %xmm3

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
