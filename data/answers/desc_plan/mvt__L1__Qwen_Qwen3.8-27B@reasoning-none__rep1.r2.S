	.text
	.globl mvt
	.type mvt, @function
	.code32

mvt:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Args:
	# %rdi: n
	# %rsi: x1
	# %rdx: x2
	# %rcx: y1
	# %r8:  y2
	# %r9:  A

	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = x1
	movq	%rdx, %r14		# r14 = x2
	movq	%rcx, %r15		# r15 = y1

	# We need to save y2 and A.
	# Allocate stack space.
	# 16 bytes for A, 16 bytes for y2, 32 bytes for temp buffer. Total 64.
	# Align stack to 16 bytes.
	subq	$64, %rsp
	
	movq	%r9, 0(%rsp)		# Save A
	movq	%r8, 8(%rsp)		# Save y2
	# 16(%rsp) to 48(%rsp) is temp buffer (32 bytes for ymm)

	# Phase 1: x1[i] += dot(A[i,:], y1)
	movq	%r12, %rcx		# i = 0
	cmpq	$0, %r12
	jle	.Lend_phase1

.Lp1_loop:
	# Compute A_row_start = A + i * n
	movq	0(%rsp), %rax		# rax = A
	movq	%rcx, %rdx
	imulq	%r12, %rdx		# rdx = i * n
	leaq	(%rax, %rdx, 8), %rdx	# rdx = A + i*n*8

	# Compute x1_elem = x1 + i
	leaq	(%r13, %rcx, 8), %r8	# r8 = x1 + i*8

	# Inner dot product
	vxorps	%ymm0, %ymm0, %ymm0
	movq	%r15, %rsi		# rsi = y1

	# Vector part: 4 elements at a time
	movq	%r12, %rax		# rax = n
	shrq	$2, %rax		# rax = n / 4
	# j goes from 0 to rax-1
	
	jmp	.Lp1_vec_check

.Lp1_vec_body:
	vmovupd	(%rdx), %ymm1
	vmovupd	(%rsi), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$32, %rdx		# A_ptr += 32
	addq	$32, %rsi		# y1_ptr += 32
	decq	%rax

.Lp1_vec_check:
	jg	.Lp1_vec_body

	# Tail part: remaining n % 4 elements
	movq	%r12, %rax		# rax = n
	andq	$3, %rax		# rax = n % 4

	jmp	.Lp1_tail_check

.Lp1_tail_body:
	vmovupd	(%rdx), %xmm1
	vmovupd	(%rsi), %xmm2
	vmulpd	%xmm2, %xmm1, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	addq	$8, %rdx
	addq	$8, %rsi
	decq	%rax

.Lp1_tail_check:
	jg	.Lp1_tail_body

	# Reduce ymm0 to scalar
	# Store ymm0 to stack
	vmovupd	%ymm0, 16(%rsp)
	movsd	16(%rsp), %xmm1
	movsd	24(%rsp), %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	movsd	32(%rsp), %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	movsd	40(%rsp), %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

	# x1[i] += sum
	vmovsd	(%r8), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%r8)

	incq	%rcx
	cmpq	%r12, %rcx
	jl	.Lp1_loop

.Lend_phase1:

	# Phase 2: x2[i] += dot(A[:,i], y2)
	movq	%r12, %rcx		# i = 0 (column index)
	cmpq	$0, %r12
	jle	.Lend_phase2

.Lp2_loop:
	# i is in rcx
	vxorps	%ymm0, %ymm0, %ymm0
	movq	8(%rsp), %rsi		# rsi = y2
	movq	0(%rsp), %rdx		# rdx = A
	movq	%r12, %rax		# rax = n (j goes 0 to n-1)
	movq	$0, %r9		# r9 = j
	
.Lp2_inner_check:
	cmpq	%r12, %r9
	jge	.Lp2_inner_done

	# A[j][i] = A + (j*n + i)*8
	movq	%r9, %r11
	imulq	%r12, %r11		# r11 = j * n
	addq	%rcx, %r11		# r11 = j*n + i
	leaq	(%rdx, %r11, 8), %r10	# r10 = &A[j][i]
	
	vmovsd	(%r10), %xmm1
	vmovsd	(%rsi), %xmm2
	vmulpd	%xmm2, %xmm1, %xmm1
	vaddpd	%xmm1, %ymm0, %ymm0
	
	incq	%r9
	addq	$8, %rsi
	jmp	.Lp2_inner_check

.Lp2_inner_done:
	# Reduce ymm0 to scalar
	vmovupd	%ymm0, 16(%rsp)
	movsd	16(%rsp), %xmm1
	movsd	24(%rsp), %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	movsd	32(%rsp), %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	movsd	40(%rsp), %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

	# x2[i] += sum
	leaq	(%r14, %rcx, 8), %rdx
	vmovsd	(%rdx), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx)

	incq	%rcx
	cmpq	%r12, %rcx
	jl	.Lp2_loop

.Lend_phase2:

	# Epilogue
	addq	$64, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	ret

	.size mvt, .-mvt
	.section .note.GNU-stack,"",@progbits
