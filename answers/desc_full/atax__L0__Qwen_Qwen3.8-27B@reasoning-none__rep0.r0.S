	.text
	.globl	atax
	.p2align	4
	.type	atax,@function
atax:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11

	movq	%rdi, %r12	# m
	movq	%rsi, %r13	# n
	movq	%rdx, %r14	# A
	movq	%rcx, %r15	# x
	movq	%r8,  %r10	# y
	movq	%r9,  %r11	# tmp

	# Zero y[0..n-1]
	movq	%r13, %rax
	je	.Lzero_done
	movapd	%xmm0, %xmm0
	movq	%r13, %rcx
	movq	%r10, %rsi	# rsi = y ptr for zeroing
.Lzl:
	movsd	%xmm0, (%rsi)
	addq	$8, %rsi
	decq	%rcx
	jne	.Lzl
.Lzero_done:

	# Outer loop i = 0..m-1
	movq	$0, %rax	# rax = i
	cmpq	%r12, %rax
	jge	.Ldone

.Louter:
	# Compute row_ptr = A + i*n*8
	movq	%rax, %rbx
	imulq	%r13, %rbx
	salq	$3, %rbx
	lea	(%r14, %rbx), %r14	# r14 = row_ptr (temporarily)
	# Save A base? We need A later. Let me use a different reg.
	# Let me use rsi for row_ptr, keep r14 = A.

	# Redo: use rsi = row_ptr
	movq	%rax, %rbx
	imulq	%r13, %rbx
	salq	$3, %rbx
	lea	(%r14, %rbx), %rsi	# rsi = row_ptr

	# Dot product
	movapd	%xmm0, %xmm1
	movq	%r13, %rcx
	je	.Ldot_done
	movq	%r15, %rdi	# rdi = x ptr
.Ldl:
	movsd	(%rsi), %xmm2
	movsd	(%rdi), %xmm3
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm1
	addq	$8, %rsi
	addq	$8, %rdi
	decq	%rcx
	jne	.Ldl
.Ldot_done:

	# tmp[i] = xmm1
	movq	%rax, %rbx
	salq	$3, %rbx
	movsd	%xmm1, (%r11, %rbx)

	# Update y[j] += row[j] * tmp[i]
	movsd	(%r11, %rbx), %xmm2	# xmm2 = tmp[i]
	movq	%r13, %rcx
	je	.Lupd_done
	# row_ptr was clobbered. Recompute:
	movq	%rax, %rbx
	imulq	%r13, %rbx
	salq	$3, %rbx
	lea	(%r14, %rbx), %rsi	# rsi = row_ptr
	movq	%r10, %rdi	# rdi = y ptr

.Lul:
	movsd	(%rsi), %xmm3
	mulsd	%xmm2, %xmm3
	movsd	(%rdi), %xmm4
	addsd	%xmm3, %xmm4
	movsd	%xmm4, (%rdi)
	addq	$8, %rsi
	addq	$8, %rdi
	decq	%rcx
	jne	.Lul
.Lupd_done:

	# i++
	incq	%rax
	cmpq	%r12, %rax
	jl	.Louter

.Ldone:
	popl	%r11
	popl	%r10
	popl	%r15
	popl	%r14
	popl	%r13
	popl	%r12
	popl	%rbx
	popl	%rbp
	ret
	.size	atax, .-atax
	.section	.note.GNU-stack,"",@progbits
