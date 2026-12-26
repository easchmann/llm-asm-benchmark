	.text
	.globl heat3d
	.type heat3d, @function

heat3d:
	push %rbx
	push %rbp
	push %r12
	push %r13
	push %r14
	push %r15

	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	mov %rdx, %r12		# r12 = A
	mov %rcx, %r13		# r13 = B
	mov %rsi, %r14
	shl $3, %r14		# r14 = n*8
	mov %rsi, %r15
	imul %r15, %r15		# r15 = n*n
	shl $3, %r15		# r15 = n*n*8
	mov %rsi, %rbp
	sub $1, %rbp		# rbp = n-1

	# tsteps countdown loop
	dec %rdi
.Lts:

	# ============ Pass 1: B[i][j][k] = f(A) ============
	mov $1, %rbx		# i = 1
.Li1:
	mov $1, %r11		# j = 1
.Lj1:
	# base = (i*n^2 + j*n) * 8
	mov %rbx, %rax
	imul %r15, %rax		# rax = i * n^2*8
	mov %r11, %r9
	imul %r14, %r9		# r9  = j * n*8
	add %r9, %rax		# rax = base

	# Set up pointers for k=1
	add %r12, %rax		# rax = A + base
	add $8, %rax		# rax = A[i][j][1]
	mov %rax, %r10
	sub %r15, %r10		# r10 = A[i-1][j][1]
	mov %rax, %r8
	sub %r14, %r8		# r8  = A[i][j-1][1]
	mov %rax, %rdx
	sub %r12, %rdx		# rdx = base + 8
	add %r13, %rdx		# rdx = B[i][j][1]

	# k loop: n-2 iterations
	mov %rbp, %rcx
	dec %rcx		# rcx = n-2
.Lk1:
	movsd (%rax), %xmm0		# A[i][j][k]
	movsd (%r10), %xmm1		# A[i-1][j][k]
	movsd (%rax,%r15), %xmm2	# A[i+1][j][k]
	movsd (%r8), %xmm3		# A[i][j-1][k]
	movsd (%rax,%r14), %xmm4	# A[i][j+1][k]
	movsd -8(%rax), %xmm5		# A[i][j][k-1]
	movsd 8(%rax), %xmm6		# A[i][j][k+1]

	# 0.125 * (2*center + 6 neighbors)
	addsd %xmm0, %xmm1		# A_im + A_c
	addsd %xmm0, %xmm2		# A_ip + A_c
	addsd %xmm2, %xmm1		# A_im + A_ip + 2*A_c
	addsd %xmm3, %xmm1		# + A_jm
	addsd %xmm4, %xmm1		# + A_jp
	addsd %xmm5, %xmm1		# + A_km
	addsd %xmm6, %xmm1		# + A_kp
	mulsd .LC0(%rip), %xmm1		# * 0.125

	movsd %xmm1, (%rdx)

	add $8, %rax
	add $8, %r10
	add $8, %r8
	add $8, %rdx
	dec %rcx
	jne .Lk1

	inc %r11
	cmp %rbp, %r11
	jl .Lj1
	inc %rbx
	cmp %rbp, %rbx
	jl .Li1

	# ============ Pass 2: A[i][j][k] = f(B) ============
	mov $1, %rbx
.Li2:
	mov $1, %r11
.Lj2:
	# base = (i*n^2 + j*n) * 8
	mov %rbx, %rax
	imul %r15, %rax
	mov %r11, %r9
	imul %r14, %r9
	add %r9, %rax

	# Set up pointers for k=1 (reading B, writing A)
	add %r13, %rax		# rax = B + base
	add $8, %rax		# rax = B[i][j][1]
	mov %rax, %r10
	sub %r15, %r10		# r10 = B[i-1][j][1]
	mov %rax, %r8
	sub %r14, %r8		# r8  = B[i][j-1][1]
	mov %rax, %rdx
	sub %r13, %rdx		# rdx = base + 8
	add %r12, %rdx		# rdx = A[i][j][1]

	mov %rbp, %rcx
	dec %rcx
.Lk2:
	movsd (%rax), %xmm0
	movsd (%r10), %xmm1
	movsd (%rax,%r15), %xmm2
	movsd (%r8), %xmm3
	movsd (%rax,%r14), %xmm4
	movsd -8(%rax), %xmm5
	movsd 8(%rax), %xmm6

	addsd %xmm0, %xmm1
	addsd %xmm0, %xmm2
	addsd %xmm2, %xmm1
	addsd %xmm3, %xmm1
	addsd %xmm4, %xmm1
	addsd %xmm5, %xmm1
	addsd %xmm6, %xmm1
	mulsd .LC0(%rip), %xmm1

	movsd %xmm1, (%rdx)

	add $8, %rax
	add $8, %r10
	add $8, %r8
	add $8, %rdx
	dec %rcx
	jne .Lk2

	inc %r11
	cmp %rbp, %r11
	jl .Lj2
	inc %rbx
	cmp %rbp, %rbx
	jl .Li2

	# Next timestep
	dec %rdi
	jne .Lts

	# Epilogue
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbp
	pop %rbx
	ret
	.size heat3d, .-heat3d

	.section .rodata
.LC0:
	.double 0.125
