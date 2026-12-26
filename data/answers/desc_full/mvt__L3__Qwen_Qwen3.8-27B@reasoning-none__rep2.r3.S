	.text
	.globl mvt
	.type mvt, @function

mvt:
	# Arguments (System V AMD64 ABI):
	# %rdi = n
	# %rsi = x1
	# %rdx = x2
	# %rcx = y_1
	# %r8  = y_2
	# %r9  = A

	push %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	push %r11

	mov %rdi, %r15      # n
	mov %rsi, %r13      # x1
	mov %rdx, %r14      # x2
	mov %rcx, %rbx      # y_1
	mov %r8,  %r12      # y_2
	mov %r9,  %r11      # A

	# Compute x1 += A * y_1
	# for i in 0..n-1:
	#   sum = 0
	#   for j in 0..n-1:
	#     sum += A[i*n + j] * y_1[j]
	#   x1[i] += sum

	movq $0, %r10       # i = 0
	cmpq %r15, %r10
	jge .Lx1_done_outer

.Lx1_outer:
	movq %r15, %r9
	imulq %r10, %r9
	leaq (%r11, %r9, 8), %r9   # r9 = &A[i*n]

	vxorpd %xmm0, %xmm0, %xmm0 # sum = 0
	movq $0, %rcx               # j = 0

.Lx1_inner:
	cmpq %r15, %rcx
	jge .Lx1_inner_done

	vmovsd (%r9, %rcx, 8), %xmm1
	vmulsd (%rbx, %rcx, 8), %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0

	addq $1, %rcx
	jmp .Lx1_inner

.Lx1_inner_done:
	# x1[i] += sum
	# x1[i] is at (%r13, %r10, 8)
	vmovsd (%r13, %r10, 8), %xmm1
	vaddsd %xmm0, %xmm1, %xmm1
	vmovsd %xmm1, (%r13, %r10, 8)

	addq $1, %r10
	cmpq %r15, %r10
	jl .Lx1_outer

.Lx1_done_outer:

	# Compute x2 += A^T * y_2
	# for i in 0..n-1:
	#   sum = 0
	#   for j in 0..n-1:
	#     sum += A[j*n + i] * y_2[j]
	#   x2[i] += sum

	movq $0, %r10       # i = 0
	cmpq %r15, %r10
	jge .Lx2_done_outer

.Lx2_outer:
	vxorpd %xmm0, %xmm0, %xmm0 # sum = 0
	movq $0, %rcx               # j = 0

.Lx2_inner:
	cmpq %r15, %rcx
	jge .Lx2_inner_done

	# A[j*n + i] is at A + j*n + i
	movq %r15, %r9
	imulq %rcx, %r9
	addq %r10, %r9
	vmovsd (%r11, %r9, 8), %xmm1
	vmulsd (%r12, %rcx, 8), %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0

	addq $1, %rcx
	jmp .Lx2_inner

.Lx2_inner_done:
	# x2[i] += sum
	# x2[i] is at (%r14, %r10, 8)
	vmovsd (%r14, %r10, 8), %xmm1
	vaddsd %xmm0, %xmm1, %xmm1
	vmovsd %xmm1, (%r14, %r10, 8)

	addq $1, %r10
	cmpq %r15, %r10
	jl .Lx2_outer

.Lx2_done_outer:

	pop %r11
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret

	.size mvt, .-mvt
