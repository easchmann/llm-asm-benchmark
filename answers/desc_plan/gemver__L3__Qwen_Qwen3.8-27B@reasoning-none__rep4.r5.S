	.section .text
	.globl gemver
	.type gemver, @function

gemver:
	# Prologue
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r10
	pushq %r11
	subq $8, %rsp

	# Load arguments
	# rdi = n
	# xmm0 = alpha
	# xmm1 = beta
	# rdx = A
	# rcx = u1
	# r8 = v1
	# r9 = u2
	# stack: v2, w, x, y, z
	#
	# RSP on entry = R0
	# push rbp -> R0-8
	# mov rbp, rsp -> rbp = R0-8
	# push rbx -> rbp-8
	# push r12 -> rbp-16
	# push r13 -> rbp-24
	# push r14 -> rbp-32
	# push r15 -> rbp-40
	# push r10 -> rbp-48
	# push r11 -> rbp-56
	# sub rsp, 8 -> rsp = rbp-64
	#
	# Original stack args (at R0 + 0, 8, 16, 24, 32):
	# R0 = rbp + 8
	# So:
	# v2 is at [rbp + 8 + 0] = [rbp + 8]
	# w  is at [rbp + 8 + 8] = [rbp + 16]
	# x  is at [rbp + 8 + 16] = [rbp + 24]
	# y  is at [rbp + 8 + 24] = [rbp + 32]
	# z  is at [rbp + 8 + 32] = [rbp + 40]

	movq %rdi, %r12        # n
	movsd %xmm0, %xmm14   # alpha
	movsd %xmm1, %xmm15   # beta
	movq %rdx, %r13        # A
	movq %rcx, %r14        # u1
	movq %r8, %r15         # v1
	movq %r9, %rbx         # u2

	movq 8(%rbp), %rcx     # v2
	movq 16(%rbp), %r8     # w
	movq 24(%rbp), %r9     # x
	movq 32(%rbp), %r10    # y
	movq 40(%rbp), %r11    # z

	# Phase 1: A += u1*v1^T + u2*v2^T
	# i: 0..n-1
	movq $0, %rax
.Lp1_loop_i:
	cmpq %r12, %rax
	je .Lp1_done

	# Load u1[i] and u2[i]
	leaq (%r14, %rax, 8), %rdi
	vmovsd 0(%rdi), %xmm0
	vbroadcastsd %xmm0, %ymm0

	leaq (%rbx, %rax, 8), %rdi
	vmovsd 0(%rdi), %xmm1
	vbroadcastsd %xmm1, %ymm1

	# A row pointer: r13 + rax * n * 8
	movq %r12, %rdx
	imulq %rax, %rdx
	shlq $3, %rdx
	addq %r13, %rdx  # %rdx = &A[i][0]

	# j loop
	movq $0, %rsi
.Lp1_loop_j:
	cmpq %r12, %rsi
	je .Lp1_next_i

	# Vectorized 4 elements if possible
	movq %r12, %rdi
	subq %rsi, %rdi
	cmpq $4, %rdi
	jl .Lp1_scalar_j

	# Load v1[j..j+3]
	leaq (%r15, %rsi, 8), %rdi
	vmovupd 0(%rdi), %ymm2

	# Load v2[j..j+3]
	leaq (%rcx, %rsi, 8), %rdi
	vmovupd 0(%rdi), %ymm3

	# Load A[i*n + j .. j+3]
	leaq (%rdx, %rsi, 8), %rdi
	vmovupd 0(%rdi), %ymm4

	# A += u1_i * v1_vec + u2_i * v2_vec
	vmulpd %ymm0, %ymm2, %ymm2
	vmulpd %ymm1, %ymm3, %ymm3
	vaddpd %ymm2, %ymm3, %ymm2
	vaddpd %ymm4, %ymm2, %ymm4
	vmovupd %ymm4, 0(%rdi)

	addq $4, %rsi
	jmp .Lp1_loop_j

.Lp1_scalar_j:
	cmpq %r12, %rsi
	je .Lp1_next_i

.Lp1_scalar_loop:
	leaq (%r15, %rsi, 8), %rdi
	vmovsd 0(%rdi), %xmm2
	leaq (%rcx, %rsi, 8), %rdi
	vmovsd 0(%rdi), %xmm3
	leaq (%rdx, %rsi, 8), %rdi
	vmovsd 0(%rdi), %xmm4

	vmulpd %xmm0, %xmm2, %xmm2
	vmulpd %xmm1, %xmm3, %xmm3
	vaddpd %xmm2, %xmm3, %xmm2
	vaddpd %xmm4, %xmm2, %xmm2
	vmovsd %xmm2, 0(%rdi)

	addq $1, %rsi
	cmpq %r12, %rsi
	jl .Lp1_scalar_loop

.Lp1_next_i:
	addq $1, %rax
	jmp .Lp1_loop_i

.Lp1_done:
	# Phase 2: x += beta * (A^T * y) + z
	# Vectorize over i (columns of A)
	# i_base: 0, 4, 8...
	movq $0, %rax
.Lp2_loop_i_base:
	cmpq %r12, %rax
	je .Lp2_done

	movq %r12, %rdi
	subq %rax, %rdi
	cmpq $4, %rdi
	jl .Lp2_scalar_i_base

	vxorpd %ymm0, %ymm0, %ymm0  # acc = 0

	movq $0, %rdx
.Lp2_loop_j:
	cmpq %r12, %rdx
	je .Lp2_finish_i_base

	leaq (%r10, %rdx, 8), %rdi
	vmovsd 0(%rdi), %xmm1
	vbroadcastsd %xmm1, %ymm1

	# A[j*n + i_base .. i_base+3]
	movq %r12, %rsi
	imulq %rdx, %rsi
	shlq $3, %rsi
	leaq (%r13, %rsi, 1), %rsi
	leaq (%rsi, %rax, 8), %rsi
	vmovupd 0(%rsi), %ymm2

	vmulpd %ymm1, %ymm2, %ymm2
	vaddpd %ymm0, %ymm2, %ymm0

	addq $1, %rdx
	jmp .Lp2_loop_j

.Lp2_finish_i_base:
	# ymm0 = acc
	# Compute: x[i_base..] += beta * acc + z[i_base..]
	
	# Load x[i_base..i_base+3]
	leaq (%r9, %rax, 8), %rdx
	vmovupd 0(%rdx), %ymm2
	
	# Load z[i_base..i_base+3]
	leaq (%r11, %rax, 8), %rdi
	vmovupd 0(%rdi), %ymm3
	
	# Broadcast beta
	vbroadcastsd %xmm15, %ymm4
	
	# Multiply acc by beta
	vmulpd %ymm0, %ymm4, %ymm4  # ymm4 = beta * acc
	
	# Add z
	vaddpd %ymm3, %ymm4, %ymm4  # ymm4 += z
	
	# Add x
	vaddpd %ymm2, %ymm4, %ymm4  # ymm4 += x
	
	# Store to x
	vmovupd %ymm4, 0(%rdx)

	addq $4, %rax
	jmp .Lp2_loop_i_base

.Lp2_scalar_i_base:
	cmpq %r12, %rax
	je .Lp2_done

.Lp2_scalar_loop:
	movq %rax, %rdx
	vxorpd %xmm0, %xmm0, %xmm0  # acc = 0

	movq $0, %rsi
.Lp2_scalar_loop_j:
	cmpq %r12, %rsi
	je .Lp2_scalar_finish

	leaq (%r10, %rsi, 8), %rdi
	vmovsd 0(%rdi), %xmm1

	movq %r12, %rcx
	imulq %rsi, %rcx
	shlq $3, %rcx
	leaq (%r13, %rcx, 1), %rcx
	leaq (%rcx, %rdx, 8), %rcx
	vmovsd 0(%rcx), %xmm2

	vmulpd %xmm1, %xmm2, %xmm2
	vaddpd %xmm0, %xmm2, %xmm0

	addq $1, %rsi
	jmp .Lp2_scalar_loop_j

.Lp2_scalar_finish:
	leaq (%r9, %rdx, 8), %rdi
	vmovsd 0(%rdi), %xmm2
	leaq (%r11, %rdx, 8), %rdi
	vmovsd 0(%rdi), %xmm3

	# xmm0 = acc, xmm2 = x[i], xmm3 = z[i]
	vmulpd %xmm15, %xmm0, %xmm0
	vaddpd %xmm3, %xmm0, %xmm0
	vaddpd %xmm2, %xmm0, %xmm0

	leaq (%r9, %rdx, 8), %rdi
	vmovsd %xmm0, 0(%rdi)

	addq $1, %rax
	cmpq %r12, %rax
	jl .Lp2_scalar_loop

.Lp2_done:
	# Phase 3: w += alpha * (A * x)
	movq $0, %rax
.Lp3_loop_i:
	cmpq %r12, %rax
	je .Lp3_done

	vxorpd %ymm0, %ymm0, %ymm0  # acc vector = 0
	vxorpd %xmm4, %xmm4, %xmm4  # scalar remainder acc = 0

	movq $0, %rdx
.Lp3_loop_j:
	cmpq %r12, %rdx
	je .Lp3_remainder_j

	movq %r12, %rdi
	subq %rdx, %rdi
	cmpq $4, %rdi
	jl .Lp3_scalar_j

	# A[i*n + j .. j+3]
	movq %r12, %rsi
	imulq %rax, %rsi
	shlq $3, %rsi
	leaq (%r13, %rsi, 1), %rsi
	leaq (%rsi, %rdx, 8), %rsi
	vmovupd 0(%rsi), %ymm1

	# x[j .. j+3]
	leaq (%r9, %rdx, 8), %rdi
	vmovupd 0(%rdi), %ymm2

	vmulpd %ymm1, %ymm2, %ymm2
	vaddpd %ymm0, %ymm2, %ymm0

	addq $4, %rdx
	jmp .Lp3_loop_j

.Lp3_scalar_j:
	cmpq %r12, %rdx
	je .Lp3_finish_i

.Lp3_scalar_loop:
	movq %r12, %rsi
	imulq %rax, %rsi
	shlq $3, %rsi
	leaq (%r13, %rsi, 1), %rsi
	leaq (%rsi, %rdx, 8), %rsi
	vmovsd 0(%rsi), %xmm1

	leaq (%r9, %rdx, 8), %rdi
	vmovsd 0(%rdi), %xmm2

	vmulpd %xmm1, %xmm2, %xmm2
	vaddpd %xmm4, %xmm2, %xmm4

	addq $1, %rdx
	cmpq %r12, %rdx
	jl .Lp3_scalar_loop

.Lp3_finish_i:
	# Sum ymm0 (4 doubles) into a scalar
	# ymm0: [a, b, c, d]
	
	# Extract high 128 bits: xmm1 = [c, d]
	vextractf128 $1, %ymm0, %xmm1
	
	# Add low 128 bits: xmm1 = [a+c, b+d]
	vaddpd %xmm0, %xmm1, %xmm1
	
	# Now need to add the two 64-bit halves of xmm1
	# Use shufpd to swap, then add
	movapd %xmm1, %xmm2
	shufpd $1, %xmm2, %xmm2    # xmm2 = [b+d, a+c]
	vaddpd %xmm1, %xmm2, %xmm2  # xmm2 = [(a+c)+(b+d), (b+d)+(a+c)]
	
	# Extract low 64 bits as scalar
	# Instead of movlpd, use vmovlpd or just use the low part
	# Let's use shufpd to get the first element
	shufpd $0, %xmm2, %xmm2    # xmm2 = [(a+c)+(b+d), (a+c)+(b+d)]
	
	# Add scalar remainder
	vaddpd %xmm4, %xmm2, %xmm2
	
	# Multiply by alpha
	vmulpd %xmm14, %xmm2, %xmm2
	
	# Add to w[i]
	leaq (%r8, %rax, 8), %rdi
	vmovsd 0(%rdi), %xmm3
	vaddpd %xmm2, %xmm3, %xmm3
	vmovsd %xmm3, 0(%rdi)

	addq $1, %rax
	jmp .Lp3_loop_i

.Lp3_done:
.Lexit:
	addq $8, %rsp
	popq %r11
	popq %r10
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.section .note.GNU-stack,"",@progbits
