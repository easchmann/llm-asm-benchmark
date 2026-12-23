	.text
	.globl gemver
	.type gemver, @function

gemver:
	pushq %rbp
	movq  %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r10
	pushq %r11
	pushq %rax
	subq  $16, %rsp

	# Save parameters
	movq  %rdi, %r12        # r12 = n
	movq  %rcx, %r13        # r13 = A
	movq  %r8,  %r14        # r14 = u1
	movq  %r9,  %r15        # r15 = v1
	movq  8(%rbp), %r10     # r10 = u2
	movq  16(%rbp), %r11    # r11 = v2
	movq  24(%rbp), %r8     # r8  = w
	movq  32(%rbp), %r9     # r9  = x
	movq  40(%rbp), %rbx    # rbx = y
	movq  48(%rbp), %rax    # rax = z

	cmpq $0, %r12
	jle  .Ldone

	# === Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ===
	movq $0, %rdx           # i = 0
.Louter:
	cmpq %r12, %rdx
	jge  .Lstep2

	# Load u1[i] and u2[i]
	movq %rdx, %rax
	sall $3, %rax
	movsd 0(%r14, %rax, 1), %xmm2    # xmm2 = u1[i]
	movsd 0(%r10, %rax, 1), %xmm3    # xmm3 = u2[i]

	# Row base: A + i*n*8
	movq %rdx, %rax
	imulq %r12, %rax
	sall $3, %rax
	movq %rax, %r11         # r11 = row base

	movq $0, %rax           # j = 0
.Linner:
	cmpq %r12, %rax
	jge  .Lend_inner

	movq %rax, %rdx
	sall $3, %rdx           # rdx = j*8

	# A[i][j]
	movsd 0(%r13, %r11, 1), %xmm4
	addq %rdx, %r11
	movsd 0(%r13, %r11, 1), %xmm4
	subq %rdx, %r11

	# v1[j]
	movsd 0(%r15, %rdx, 1), %xmm5
	# v2[j]
	movq %r11, %rcx
	movsd 0(%r11, %rdx, 1), %xmm6

	# Compute: u1[i]*v1[j] + u2[i]*v2[j]
	mulsd %xmm5, %xmm2      # xmm2 = u1[i]*v1[j]
	mulsd %xmm6, %xmm3      # xmm3 = u2[i]*v2[j]
	addsd %xmm3, %xmm2      # xmm2 = sum
	addsd %xmm2, %xmm4      # xmm4 = A[i][j] + sum
	movsd %xmm4, 0(%r13, %r11, 1)
	addq %rdx, %r11
	movsd %xmm4, 0(%r13, %r11, 1)
	subq %rdx, %r11

	addq $1, %rax
	jmp  .Linner
.Lend_inner:
	addq $1, %rdx
	jmp  .Louter
.Lstep2:

	# === Step 2: x[i] += beta * (A^T * y)[i] + z[i] ===
	movq $0, %rdx           # i = 0
.Lx_loop:
	cmpq %r12, %rdx
	jge  .Lstep3

	# Accumulate sum = 0
	pxor %xmm4, %xmm4
	movq $0, %rax           # j = 0
.Lx_inner:
	cmpq %r12, %rax
	jge  .Lx_inner_done

	# A[j][i] = A + j*n + i
	movq %rax, %rcx
	imulq %r12, %rcx
	addq %rdx, %rcx
	sall $3, %rcx
	movsd 0(%r13, %rcx, 1), %xmm5   # A[j][i]

	# y[j]
	movq %rax, %rcx
	sall $3, %rcx
	movsd 0(%rbx, %rcx, 1), %xmm6   # y[j]

	mulsd %xmm6, %xmm5
	addsd %xmm5, %xmm4

	addq $1, %rax
	jmp  .Lx_inner
.Lx_inner_done:
	# xmm4 = (A^T * y)[i]
	# x[i] += beta * xmm4 + z[i]
	movq %rdx, %rax
	sall $3, %rax

	# Load x[i]
	movsd 0(%r9, %rax, 1), %xmm5

	# beta * xmm4
	movsd %xmm1, %xmm6
	mulsd %xmm4, %xmm6      # xmm6 = beta * sum
	addsd %xmm6, %xmm5      # x[i] + beta*sum

	# Add z[i]
	movsd 0(%rax, %rax, 1), %xmm6
	addsd %xmm6, %xmm5
	movsd %xmm5, 0(%r9, %rax, 1)

	addq $1, %rdx
	jmp  .Lx_loop
.Lstep3:

	# === Step 3: w[i] += alpha * (A * x)[i] ===
	movq $0, %rdx           # i = 0
.Lw_loop:
	cmpq %r12, %rdx
	jge  .Ldone

	# Row base: A + i*n*8
	movq %rdx, %rax
	imulq %r12, %rax
	sall $3, %rax
	movq %rax, %rcx         # rcx = row base

	pxor %xmm4, %xmm4
	movq $0, %rax           # j = 0
.Lw_inner:
	cmpq %r12, %rax
	jge  .Lw_inner_done

	movq %rax, %r11
	sall $3, %r11           # r11 = j*8

	# A[i][j]
	movsd 0(%r13, %rcx, 1), %xmm5
	addq %r11, %rcx
	movsd 0(%r13, %rcx, 1), %xmm5
	subq %r11, %rcx

	# x[j]
	movsd 0(%r9, %r11, 1), %xmm6

	mulsd %xmm6, %xmm5
	addsd %xmm5, %xmm4

	addq $1, %rax
	jmp  .Lw_inner
.Lw_inner_done:
	# w[i] += alpha * xmm4
	movq %rdx, %rax
	sall $3, %rax

	movsd 0(%r8, %rax, 1), %xmm5    # w[i]
	movsd %xmm0, %xmm6
	mulsd %xmm4, %xmm6
	addsd %xmm6, %xmm5
	movsd %xmm5, 0(%r8, %rax, 1)

	addq $1, %rdx
	jmp  .Lw_loop
.Ldone:
	leave
	ret
	.size gemver, .-gemver
