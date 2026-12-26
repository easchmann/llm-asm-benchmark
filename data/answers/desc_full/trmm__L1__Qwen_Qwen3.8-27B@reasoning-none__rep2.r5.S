	.text
	.globl	trmm
	.type	trmm,@function

trmm:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r8
	pushq	%r9
	pushq	%r10
	pushq	%r11
	subq	$8, %rsp

	movq	%rdi, %r12
	movq	%rsi, %r13
	movsd	(%rdx), %xmm0
	movq	%rcx, %r14
	movq	%rdx, %r15

	cmpq	$1, %r12
	je	L_done

	movq	$0, %rbx

.L_i_loop:
	movq	%r12, %rax
	decq	%rax
	cmpq	%rbx, %rax
	jge	L_done

	# Precompute A[i+1..m-1][i] column pointer base: &A[(i+1)*m + i]
	movq	%rbx, %r8
	addq	$1, %r8
	imulq	%r12, %r8
	addq	%rbx, %r8
	salq	$3, %r8
	addq	%r14, %r8        # r8 = &A[(i+1)*m + i]

	movq	%r13, %r9        # j = 0

.L_j_loop:
	cmpq	%r13, %r9
	jge	.L_next_i

	# B[i][j] index = i*n + j
	movq	%rbx, %r10
	imulq	%r13, %r10
	addq	%r9, %r10
	salq	$3, %r10
	addq	%r15, %r10       # r10 = &B[i][j]

	movsd	(%r10), %xmm1   # load B[i][j]
	vxorps	%xmm2, %xmm2, %xmm2  # sum = 0

	# k loop: k from i+1 to m-1
	movq	%rbx, %r11
	addq	$1, %r11          # k = i+1

.L_k_loop:
	cmpq	%r12, %r11
	jge	.L_k_done

	# A[k][i] is at r8 + (k - (i+1))*m*8
	# B[k][j] is at (k-i-1)*n*8 offset from &B[(i+1)*j]... let's compute directly
	# B[k][j] = B[i][j] + (k-i)*n*8

	movq	%r11, %rax
	subq	%rbx, %rax        # rax = k - i
	subq	$1, %rax          # rax = k - i - 1

	# A[k][i] = r8 + (k-i-1)*m*8
	movq	%rax, %rcx
	imulq	%r12, %rcx
	salq	$3, %rcx
	addq	%r8, %rcx
	movsd	(%rcx), %xmm3

	# B[k][j] = B[i][j] + (k-i)*n*8
	movq	%r11, %rax
	subq	%rbx, %rax        # rax = k - i
	imulq	%r13, %rax
	salq	$3, %rax
	addq	%r10, %rax
	movsd	(%rax), %xmm4

	mulsd	%xmm4, %xmm3
	addsd	%xmm3, %xmm2

	addq	$1, %r11
	jmp	.L_k_loop

.L_k_done:
	# B[i][j] = alpha * (B[i][j] + sum)
	mulsd	%xmm2, %xmm0     # alpha * sum
	addsd	%xmm0, %xmm1     # B[i][j] + alpha*sum
	movsd	%xmm1, (%r10)

	addq	$1, %r9
	jmp	.L_j_loop

.L_next_i:
	addq	$1, %rbx
	jmp	.L_i_loop

L_done:
	addq	$8, %rsp
	popq	%r11
	popq	%r10
	popq	%r9
	popq	%r8
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	trmm, .-trmm
