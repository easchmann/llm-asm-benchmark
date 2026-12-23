	.text
	.globl gemver
	.type gemver, @function

gemver:
	# System V AMD64 calling convention:
	# rdi = n
	# xmm0 = alpha (double)
	# xmm1 = beta (double)
	# rsi = A
	# rdx = u1
	# rcx = v1
	# r8 = u2
	# r9 = v2
	# Stack: w, x, y, z

	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Save arguments to registers
	# r11 = n, r10 = A, r8 = u1, r9 = v1, r12 = u2, r13 = v2
	# rbx = w, r14 = x, r15 = y, rsi = z

	# First save u2 and v2 before overwriting r8, r9
	movq %r8, %r12        # r12 = u2
	movq %r9, %r13        # r13 = v2
	movq %rdi, %r11       # r11 = n
	movq %rsi, %r10       # r10 = A
	movq %rdx, %r8        # r8 = u1
	movq %rcx, %r9        # r9 = v1
	movq 8(%rbp), %rbx    # rbx = w
	movq 16(%rbp), %r14   # r14 = x
	movq 24(%rbp), %r15   # r15 = y
	movq 32(%rbp), %rsi   # rsi = z

	# xmm0 = alpha, xmm1 = beta

	# Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	movq $0, %rax
.Lloop1_i:
	cmpq %r11, %rax
	jge .Lend1
	movq %r11, %rcx
	imulq %rax, %rcx      # rcx = i*n
	movq %r11, %r13       # temp
	movq $0, %r13
.Lloop1_j:
	cmpq %r11, %r13
	jge .Lend1_j
	# i=rax, j=r13
	movsd (%r8,%rax*8), %xmm2   # xmm2 = u1[i]
	movsd (%r9,%r13*8), %xmm4   # xmm4 = v1[j]
	mulsd %xmm4, %xmm2          # xmm2 = u1[i]*v1[j]
	movsd (%r12,%rax*8), %xmm3  # xmm3 = u2[i]
	movsd (%r13,%r13*8), %xmm5  # xmm5 = v2[j]
	mulsd %xmm5, %xmm3          # xmm3 = u2[i]*v2[j]
	addsd %xmm3, %xmm2          # xmm2 = u1[i]*v1[j] + u2[i]*v2[j]
	# Address = A + i*n + j
	movq %r11, %rdx
	imulq %rax, %rdx            # rdx = i*n
	addq %r13, %rdx             # rdx = i*n + j
	movsd (%r10,%rdx*8), %xmm6  # xmm6 = A[i*n+j]
	addsd %xmm2, %xmm6          # xmm6 += u1[i]*v1[j] + u2[i]*v2[j]
	movsd %xmm6, (%r10,%rdx*8)  # Store back
	addq $1, %r13
	jmp .Lloop1_j
.Lend1_j:
	addq $1, %rax
	jmp .Lloop1_i
.Lend1:

	# Step 2: x[i] += beta * A[j*n+i] * y[j]
	movq $0, %rax
.Lloop2_i:
	cmpq %r11, %rax
	jge .Lend2
	movsd (%r14,%rax*8), %xmm2   # xmm2 = x[i]
	movq $0, %rcx
.Lloop2_j:
	cmpq %r11, %rcx
	jge .Lend2_j
	# i=rax, j=rcx
	movq %r11, %rdx
	imulq %rcx, %rdx            # rdx = j*n
	addq %rax, %rdx              # rdx = j*n + i
	movsd (%r10,%rdx*8), %xmm3  # xmm3 = A[j*n+i]
	movsd (%r15,%rcx*8), %xmm4  # xmm4 = y[j]
	mulsd %xmm4, %xmm3           # xmm3 = A[j*n+i] * y[j]
	mulsd %xmm1, %xmm3           # xmm3 = beta * A[j*n+i] * y[j]
	addsd %xmm3, %xmm2           # xmm2 += beta * A[j*n+i] * y[j]
	addq $1, %rcx
	jmp .Lloop2_j
.Lend2_j:
	movsd %xmm2, (%r14,%rax*8)
	addq $1, %rax
	jmp .Lloop2_i
.Lend2:

	# Step 3: x[i] += z[i]
	movq $0, %rax
.Lloop3:
	cmpq %r11, %rax
	jge .Lend3
	movsd (%r14,%rax*8), %xmm2
	movsd (%rsi,%rax*8), %xmm3
	addsd %xmm3, %xmm2
	movsd %xmm2, (%r14,%rax*8)
	addq $1, %rax
	jmp .Lloop3
.Lend3:

	# Step 4: w[i] += alpha * A[i*n+j] * x[j]
	movq $0, %rax
.Lloop4_i:
	cmpq %r11, %rax
	jge .Lend4
	movsd (%rbx,%rax*8), %xmm2   # xmm2 = w[i]
	movq $0, %rcx
.Lloop4_j:
	cmpq %r11, %rcx
	jge .Lend4_j
	# i=rax, j=rcx
	movq %r11, %rdx
	imulq %rax, %rdx            # rdx = i*n
	addq %rcx, %rdx              # rdx = i*n + j
	movsd (%r10,%rdx*8), %xmm3  # xmm3 = A[i*n+j]
	movsd (%r14,%rcx*8), %xmm4  # xmm4 = x[j]
	mulsd %xmm4, %xmm3           # xmm3 = A[i*n+j] * x[j]
	mulsd %xmm0, %xmm3           # xmm3 = alpha * A[i*n+j] * x[j]
	addsd %xmm3, %xmm2           # xmm2 += alpha * A[i*n+j] * x[j]
	addq $1, %rcx
	jmp .Lloop4_j
.Lend4_j:
	movsd %xmm2, (%rbx,%rax*8)
	addq $1, %rax
	jmp .Lloop4_i
.Lend4:

	movq %rbp, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	retq
	.size gemver, .-gemver
