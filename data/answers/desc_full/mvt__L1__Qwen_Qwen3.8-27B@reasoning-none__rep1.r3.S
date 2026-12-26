	.text
	.globl	mvt
	.type	mvt, @function

mvt:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx
	pushq	%r11

	# Arguments (System V AMD64):
	# %rdi = n
	# %rsi = x1
	# %rdx = x2
	# %rcx = y_1
	# %r8  = y_2
	# %r9  = A

	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = x1
	movq	%rdx, %r14		# r14 = x2
	movq	%rcx, %r15		# r15 = y_1
	movq	%r8,  %rbx		# rbx = y_2
	movq	%r9,  %r11		# r11 = A

	# Loop for x1: for i in 0..n-1: x1[i] += sum_j A[i*n+j] * y_1[j]
	# x1[i] = x1[i] + (A[i*n+0]*y_1[0] + A[i*n+1]*y_1[1] + ... + A[i*n+(n-1)]*y_1[n-1])
	movq	$0, %rcx		# i = 0
.Lx1_loop:
	cmpq	%r12, %rcx
	je	.Lx1_done

	# Compute pointer to row i of A: A + i*n*8
	movq	%r12, %r8
	imulq	%rcx, %r8		# r8 = i * n
	salq	$3, %r8		# r8 = i * n * 8
	addq	%r11, %r8		# r8 = &A[i*n]

	# Compute dot product of row i of A with y_1
	# sum = 0
	vxorpd	%xmm0, %xmm0, %xmm0
	movq	$0, %rdx		# j = 0
.Lx1_inner:
	cmpq	%r12, %rdx
	jge	.Lx1_inner_done

	# Load A[i*n + j] and y_1[j]
	movsd	(%r8, %rdx, 8), %xmm1
	movsd	(%r15, %rdx, 8), %xmm2
	vmulpd	%xmm1, %xmm2, %xmm3
	vaddpd	%xmm3, %xmm0, %xmm0

	incq	%rdx
	jmp	.Lx1_inner

.Lx1_inner_done:
	# x1[i] += sum
	addsd	(%r13, %rcx, 8), %xmm0
	movsd	%xmm0, (%r13, %rcx, 8)

	incq	%rcx
	jmp	.Lx1_loop

.Lx1_done:
	# Loop for x2: for i in 0..n-1: x2[i] += sum_j A[j*n+i] * y_2[j]
	# x2[i] = x2[i] + (A[0*n+i]*y_2[0] + A[1*n+i]*y_2[1] + ... + A[(n-1)*n+i]*y_2[n-1])
	movq	$0, %rcx		# i = 0
.Lx2_loop:
	cmpq	%r12, %rcx
	je	.Lx2_done

	# Compute dot product: sum over j of A[j*n + i] * y_2[j]
	vxorpd	%xmm0, %xmm0, %xmm0	# xmm0 = sum = 0
	movq	$0, %rdx		# j = 0
.Lx2_inner:
	cmpq	%r12, %rdx
	jge	.Lx2_inner_done

	# Compute A[j*n + i]: offset = (j*n + i) * 8
	movq	%r12, %r8
	imulq	%rdx, %r8		# r8 = j * n
	addq	%rcx, %r8		# r8 = j*n + i
	salq	$3, %r8		# r8 = (j*n + i) * 8
	addq	%r11, %r8		# r8 = &A[j*n + i]

	# Load A[j*n + i] and y_2[j]
	movsd	(%r8), %xmm1
	movsd	(%rbx, %rdx, 8), %xmm2
	vmulpd	%xmm1, %xmm2, %xmm3
	vaddpd	%xmm3, %xmm0, %xmm0

	incq	%rdx
	jmp	.Lx2_inner

.Lx2_inner_done:
	# x2[i] += sum
	addsd	(%r14, %rcx, 8), %xmm0
	movsd	%xmm0, (%r14, %rcx, 8)

	incq	%rcx
	jmp	.Lx2_loop

.Lx2_done:
	vzeroupper
	popq	%r11
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret

	.size	mvt, .-mvt

	.section	.note.GNU-stack,"",@progbits
