	.text
	.globl syrk
	.type syrk, @function

syrk:
	# rdi = n, rsi = m, rdx = C, rcx = A
	# xmm0 = alpha, xmm1 = beta

	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# rbx = m & -4
	movq %rsi, %rbx
	andq $-4, %rbx

	# r12 = C base, r13 = A base
	movq %rdx, %r12
	movq %rcx, %r13

	# r14 = i
	movq $0, %r14

.Louter:
	cmpq %rdi, %r14
	jge .Ldone

	# Compute C row i pointer and A row i pointer
	# r15 = C[i][0], r10 = A[i][0]
	# offset = i * 8 * n
	movq %rdi, %rax
	imulq %r14, %rax
	shlq $3, %rax
	leaq 0(%r12, %rax), %r15

	# offset = i * 8 * m
	movq %rsi, %rax
	imulq %r14, %rax
	shlq $3, %rax
	leaq 0(%r13, %rax), %r10

	# j = 0 in r11
	movq $0, %r11

.Linner:
	cmpq %r14, %r11
	jg .Lnext_i

	# A[j][0] pointer: r13 + j * 8 * m
	movq %rsi, %rax
	imulq %r11, %rax
	shlq $3, %rax
	leaq 0(%r13, %rax), %r8

	# Compute dot product of A[i][*] (r10) and A[j][*] (r8)
	vpxorq %ymm2, %ymm2, %ymm2

	# Vector part
	movq %rbx, %rax
	jz .Lvec_done

	movq %rax, %rcx
.Lvec_loop:
	subq $4, %rcx
	vmovupd 0(%r10, %rcx), %ymm3
	vmovupd 0(%r8, %rcx), %ymm4
	vmulpd %ymm4, %ymm3, %ymm3
	vaddpd %ymm3, %ymm2, %ymm2
	jnz .Lvec_loop

.Lvec_done:
	# Reduce ymm2
	vextractf128 $1, %ymm2, %xmm3
	vaddpd %xmm3, %xmm2, %xmm2
	vpermilpd $0x54, %xmm2, %xmm3
	vaddpd %xmm3, %xmm2, %xmm2
	# Get the scalar value from xmm2 into xmm3
	vmovsd %xmm2, %xmm3

	# Scalar tail from k = rbx to m-1
	movq %rbx, %rcx
	cmpq %rsi, %rcx
	jge .Ltail_done
.Ltail_loop:
	vmulsd 0(%r10, %rcx), %xmm3, %xmm3
	vaddsd 0(%r8, %rcx), %xmm3, %xmm3
	addq $8, %rcx
	cmpq %rsi, %rcx
	jl .Ltail_loop
.Ltail_done:

	# C[i][j] = beta * C[i][j] + alpha * dot
	# C[i][j] at r15 + j*8
	movq %r11, %rax
	shlq $3, %rax
	vmovsd 0(%r15, %rax), %xmm4
	vmulpd %xmm1, %xmm4, %xmm4
	vmulpd %xmm0, %xmm3, %xmm3
	vaddsd %xmm3, %xmm4, %xmm4
	vmovsd %xmm4, 0(%r15, %rax)

	addq $1, %r11
	jmp .Linner

.Lnext_i:
	addq $1, %r14
	jmp .Louter

.Ldone:
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	vzeroupper
	ret

	.size syrk, .-syrk
