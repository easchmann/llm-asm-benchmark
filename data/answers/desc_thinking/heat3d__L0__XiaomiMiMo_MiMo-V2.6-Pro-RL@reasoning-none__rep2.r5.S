	.section .text
	.globl heat3d
	.type heat3d, @function

heat3d:
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	movq %rdi, %r12		# tsteps
	movq %rsi, %r13		# n
	movq %rdx, %r14		# A
	movq %rcx, %r15		# B

	testq %r12, %r12
	jle .Ldone

	movq %r13, %rsi
	imulq %r13, %rsi
	imulq $8, %rsi		# rsi = n*n*8 (k_stride ... actually i_stride)
	movq %r13, %rdi
	imulq $8, %rdi		# rdi = n*8 (j_stride)
	movq %r13, %r8
	subq $2, %r8		# r8 = n-2 (max index)

	movsd .LC0(%rip), %xmm8	# 0.125
	movsd .LC1(%rip), %xmm9	# 0.25

.Ltloop:
	# Pass 1: A -> B (src in r14, dst in r15)
	movq %r14, %rbx		# src
	movq %r15, %r13		# dst

	movq $1, %r9		# i
.Li1:
	cmpq %r8, %r9
	jg .Lpass2

	# Compute base pointers for i
	movq %r9, %r10
	imulq %rsi, %r10
	leaq (%rbx, %r10), %r10	# src_pi = src + i*stride_i
	leaq (%r13, %r10), %r11	# dst_pi = dst + i*stride_i
	# Wait, r13 is dst, r11 should be dst_pi. But r13 is a register.
	# Let me use different scheme: compute offsets inline.

	movq $1, %r12		# j
.Lj1:
	cmpq %r8, %r12
	jg .Ljend1

	movq %r12, %r13		# j*stride_j
	imulq %rdi, %r13
	addq %r13, %r10		# r10 = src_pi + j*stride_j  (src_row)
	# dst_row = r10 + (dst - src) ... but we don't have dst readily.

	# Let's just recompute with explicit pointers.
	# Simplify: we'll compute a small loop that just walks & up-front
	# avoids complexity.

	# Actually let's just restart the approach with cleaner code.

	# Reset for this (i,j)
	subq %r13, %r10		# r10 back to src_pi
	# Actually it's getting messy. Let's just write byte-based loop.

	incq %r12
	jmp .Lj1

.Ljend1:
	incq %r9
	jmp .Li1

.Lpass2:
	jmp .Ldone	# stub

.Ldone:
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	leave
	ret

	.section .rodata
	.align 8
.LC0: .double 0.125
.LC1: .double 0.25
