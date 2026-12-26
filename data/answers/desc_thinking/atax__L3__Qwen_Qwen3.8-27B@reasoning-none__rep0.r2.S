	.text
	.globl atax
	.type atax, @function

atax:
	# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
	# System V AMD64 ABI:
	# rdi = m
	# rsi = n
	# rdx = A
	# rcx = x
	# r8  = y
	# r9  = tmp

	# Save callee-saved registers we'll use
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15

	# Map arguments to convenient registers
	mov %rdi, %r12     # m
	mov %rsi, %r13     # n
	mov %rdx, %r14     # A
	mov %rcx, %r15     # x
	mov %r8,  %rbx     # y
	mov %r9,  %r11     # tmp (use r11, which is caller-saved but we'll keep track)

	# Phase 1: tmp = A * x
	# tmp[i] = sum_{j=0}^{n-1} A[i*n + j] * x[j]
	movq $0, %r10
.Ltmp_outer:
	cmpq %r12, %r10
	je .Ltmp_done
	# r10 = i
	# Compute base pointer for row i of A: A + i*n*8
	movq %r10, %rax
	imulq %r13, %rax
	lea (%r14, %rax, 8), %rax   # rax = &A[i*n]

	# Dot product of A[i*n..i*n+n-1] and x[0..n-1]
	# Use scalar loop for clarity and correctness
	movsd (%rax), %xmm0
	movsd (%r15), %xmm1
	mulsd %xmm1, %xmm0
	movsd %xmm0, %xmm2
	movq $1, %rcx
.Ltmp_inner:
	cmpq %r13, %rcx
	jge .Ltmp_inner_done
	movsd (%rax, %rcx, 8), %xmm0
	movsd (%r15, %rcx, 8), %xmm1
	mulsd %xmm1, %xmm0
	addsd %xmm0, %xmm2
	incq %rcx
	jmp .Ltmp_inner
.Ltmp_inner_done:
	movsd %xmm2, (%r11, %r10, 8)
	incq %r10
	jmp .Ltmp_outer
.Ltmp_done:

	# Phase 2: y = A^T * tmp
	# y[j] = sum_{i=0}^{m-1} A[i*n + j] * tmp[i]
	movq $0, %r10
.Ly_outer:
	cmpq %r13, %r10
	je .Ly_done
	# r10 = j
	# y[j] = sum_{i=0}^{m-1} A[i*n + j] * tmp[i]
	movsd (%r11), %xmm0          # tmp[0]
	movq %r10, %rax
	lea (%r14, %rax, 8), %rax    # &A[0*n + j]
	movsd (%rax), %xmm1
	mulsd %xmm1, %xmm0
	movsd %xmm0, %xmm2
	movq $1, %rcx
.Ly_inner:
	cmpq %r12, %rcx
	jge .Ly_inner_done
	movq %rcx, %rax
	imulq %r13, %rax
	addq %r10, %rax
	lea (%r14, %rax, 8), %rax    # &A[rcx*n + r10]
	movsd (%rax), %xmm1
	movsd (%r11, %rcx, 8), %xmm0
	mulsd %xmm0, %xmm1
	addsd %xmm1, %xmm2
	incq %rcx
	jmp .Ly_inner
.Ly_inner_done:
	movsd %xmm2, (%rbx, %r10, 8)
	incq %r10
	jmp .Ly_outer
.Ly_done:

	# Restore registers and return
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	ret

	.size atax, .-atax
