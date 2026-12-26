	.file	"trmm.s"
	.text
	.globl	trmm
	.type	trmm, @function

trmm:
	# System V AMD64 ABI:
	# %rdi = m, %rsi = n, %xmm0 = alpha, %rdx = A, %rcx = B

	# Save callee-saved registers
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r8
	pushq	%r9
	pushq	%r10
	pushq	%r11

	# r12 = m
	# rbx = n
	# r13 = A
	# r14 = B
	# xmm0 = alpha (kept)
	# r15 = i
	# r8  = j
	# r9  = k
	# r10 = A row stride in bytes = m*8
	# r11 = B row stride in bytes = n*8

	movq	%rdi, %r12
	movq	%rsi, %rbx
	movq	%rdx, %r13
	movq	%rcx, %r14

	# r10 = m*8
	movq	%r12, %r10
	shlq	$3, %r10
	# r11 = n*8
	movq	%rbx, %r11
	shlq	$3, %r11

	movq	$0, %r15                # i = 0

.L_outer:
	cmpq	%r12, %r15
	jge	.L_done

	movq	$0, %r8                 # j = 0

.L_j_loop:
	cmpq	%rbx, %r8
	jge	.L_next_i

	# If we have at least 8 elements left, do vector path
	movq	%r8, %rax
	addq	$8, %rax
	cmpq	%rbx, %rax
	jg	.L_tail

	# Compute B_i_j_addr = B + (i*n + j)*8
	movq	%r15, %rax
	imulq	%rbx, %rax
	addq	%r8, %rax
	shlq	$3, %rax
	addq	%r14, %rax
	movq	%rax, %r11               # Save the destination address

	# Load 8 doubles from B[i][j..j+7] into ymm0
	vmovupd	(%rax), %ymm0

	# k loop: k from i+1 to m-1
	movq	%r15, %r9
	addq	$1, %r9

.L_k_loop:
	cmpq	%r12, %r9
	jge	.L_after_k

	# A[k][i] address = A + (k*m + i)*8
	movq	%r9, %rax
	imulq	%r12, %rax
	addq	%r15, %rax
	shlq	$3, %rax
	addq	%r13, %rax
	movsd	(%rax), %xmm1
	vbroadcastsd	%xmm1, %ymm1

	# B[k][j..j+7] address = B + (k*n + j)*8
	movq	%r9, %rax
	imulq	%rbx, %rax
	addq	%r8, %rax
	shlq	$3, %rax
	addq	%r14, %rax
	vmovupd	(%rax), %ymm2

	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm0, %ymm2, %ymm0

	addq	$1, %r9
	jmp	.L_k_loop

.L_after_k:
	vbroadcastsd	%xmm0, %ymm1
	vmulpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r11)

	addq	$8, %r8
	jmp	.L_j_loop

.L_tail:
	# Scalar tail
.L_tail_loop:
	cmpq	%rbx, %r8
	jge	.L_next_i

	# B[i][j] address
	movq	%r15, %rax
	imulq	%rbx, %rax
	addq	%r8, %rax
	shlq	$3, %rax
	addq	%r14, %rax
	movsd	(%rax), %xmm1

	# k loop
	movq	%r15, %r9
	addq	$1, %r9

.L_tail_k:
	cmpq	%r12, %r9
	jge	.L_tail_after

	# A[k][i] address = A + (k*m + i)*8
	movq	%r9, %rax
	imulq	%r12, %rax
	addq	%r15, %rax
	shlq	$3, %rax
	addq	%r13, %rax
	movsd	(%rax), %xmm2

	# B[k][j] address = B + (k*n + j)*8
	movq	%r9, %rax
	imulq	%rbx, %rax
	addq	%r8, %rax
	shlq	$3, %rax
	addq	%r14, %rax
	movsd	(%rax), %xmm3

	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm1

	addq	$1, %r9
	jmp	.L_tail_k

.L_tail_after:
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, (%rax)

	addq	$1, %r8
	jmp	.L_tail_loop

.L_next_i:
	addq	$1, %r15
	jmp	.L_outer

.L_done:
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
	.section	.note.GNU-stack,"",@progbits
