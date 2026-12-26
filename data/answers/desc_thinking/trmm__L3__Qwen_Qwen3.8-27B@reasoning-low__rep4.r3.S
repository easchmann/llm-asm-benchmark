	.text
	.globl trmm
	.type trmm, @function

trmm:
	pushq %rbp
	pushq %rbx
	pushq %r8
	pushq %r9
	pushq %r10
	pushq %r11
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	movq %rdi, %r12   # m
	movq %rsi, %r13   # n
	movq %rdx, %r14   # A
	movq %rcx, %r15   # B

	# Broadcast alpha into ymm1 (low double to all 4 lanes)
	vbroadcastsd %xmm0, %ymm1

	xorq %rbx, %rbx   # i = 0

.i_loop:
	# r9 = &B[i*n]
	movq %r13, %rax
	imulq %rbx, %rax
	leaq (%r15, %rax, 8), %r9

	# k starts at i+1
	leaq 1(%rbx), %r10
	cmpq %r12, %r10
	jge .scale_row

.k_loop:
	# a = A[k*m + i]
	movq %r12, %rax
	imulq %r10, %rax
	addq %rbx, %rax
	vmovsd (%r14, %rax, 8), %xmm2
	vbroadcastsd %xmm2, %ymm2

	# r11 = &B[k*n]
	movq %r13, %rax
	imulq %r10, %rax
	leaq (%r15, %rax, 8), %r11

	# Vector loop for 4-element groups
	movq %r13, %rax
	andq $-4, %rax       # rax = n & ~3
	movq %r13, %rcx
	subq %rax, %rcx      # rcx = n & 3 (scalar remainder)
	sarq $2, %rax        # rax = number of 4-groups

	xorq %r8, %r8
	testq %rax, %rax
	jz .vec_done

.vec_loop:
	vmovupd (%r11, %r8, 8), %ymm3
	vmulpd  %ymm2, %ymm3, %ymm3
	vmovupd (%r9, %r8, 8), %ymm4
	vaddpd  %ymm4, %ymm3, %ymm3
	vmovupd %ymm3, (%r9, %r8, 8)
	addq $4, %r8
	decq %rax
	jnz .vec_loop

.vec_done:
	# Scalar remainder
	testq %rcx, %rcx
	jz .k_done

.rem_loop:
	vmovsd (%r11, %r8, 8), %xmm3
	vmulsd %xmm2, %xmm3, %xmm3
	vmovsd (%r9, %r8, 8), %xmm4
	vaddsd %xmm4, %xmm3, %xmm3
	vmovsd %xmm3, (%r9, %r8, 8)
	addq $1, %r8
	decq %rcx
	jnz .rem_loop

.k_done:
	incq %r10
	cmpq %r12, %r10
	jl .k_loop

.scale_row:
	# Multiply row i of B by alpha
	movq %r13, %rax
	andq $-4, %rax
	movq %r13, %rcx
	subq %rax, %rcx
	sarq $2, %rax

	xorq %r8, %r8
	testq %rax, %rax
	jz .scl_done

.scl_vec:
	vmovupd (%r9, %r8, 8), %ymm0
	vmulpd  %ymm1, %ymm0, %ymm0
	vmovupd %ymm0, (%r9, %r8, 8)
	addq $4, %r8
	decq %rax
	jnz .scl_vec

.scl_done:
	testq %rcx, %rcx
	jz .i_done

.scl_rem:
	vmovsd (%r9, %r8, 8), %xmm3
	vmulsd %xmm1, %xmm3, %xmm3
	vmovsd %xmm3, (%r9, %r8, 8)
	addq $1, %r8
	decq %rcx
	jnz .scl_rem

.i_done:
	incq %rbx
	cmpq %r12, %rbx
	jl .i_loop

	vzeroupper
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %r11
	popq %r10
	popq %r9
	popq %r8
	popq %rbx
	popq %rbp
	ret

	.size trmm, .-trmm
