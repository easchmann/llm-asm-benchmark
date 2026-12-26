	.text
	.globl atax
	.type atax, @function

atax:
	# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
	# System V: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r10
	pushq %r11

	movq %rdi, %r12		# m
	movq %rsi, %r13		# n
	movq %rdx, %r14		# A
	movq %rcx, %r15		# x
	movq %r8, %rbx		# y
	movq %r9, %r10		# tmp

	# r12 = m, r13 = n, r14 = A, r15 = x, rbx = y, r10 = tmp

	# Check if m == 0 or n == 0
	cmpq $0, %r12
	je .Lend
	cmpq $0, %r13
	je .Lend

	# Zero y[0..n-1]
	movq %r13, %rax
.Lzero_y:
	movsd .LC1, %xmm0
	movsd %xmm0, (%rbx,%rax,8)
	addq $-1, %rax
	jne .Lzero_y

	# Outer loop: i = 0 to m-1
	movq $0, %r11		# i

.Louter:
	cmpq %r12, %r11
	je .Lend

	# tmp[i] = 0.0
	movsd .LC1, %xmm0
	movsd %xmm0, (%r10,%r11,8)

	# Inner loop 1: tmp[i] += A[i*n + j] * x[j] for j=0..n-1
	# rcx = &A[i*n]
	movq %r13, %rax
	imulq %r11, %rax
	addq %r14, %rax		# rax = &A[i*n]

	movq $0, %rdi		# j
	movsd .LC1, %xmm4	# accumulator for tmp[i]

.Linner1:
	movsd (%rax,%rdi,8), %xmm1
	movsd (%r15,%rdi,8), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm4
	addq $1, %rdi
	cmpq %r13, %rdi
	jne .Linner1

	# Store tmp[i]
	movsd %xmm4, (%r10,%r11,8)

	# Inner loop 2: y[j] += A[i*n + j] * tmp[i] for j=0..n-1
	# rax still points to A[i*n]
	movsd %xmm4, %xmm5	# tmp[i] value

	movq $0, %rdi		# j
.Linner2:
	movsd (%rax,%rdi,8), %xmm1
	mulsd %xmm5, %xmm1
	movsd (%rbx,%rdi,8), %xmm2
	addsd %xmm1, %xmm2
	movsd %xmm2, (%rbx,%rdi,8)
	addq $1, %rdi
	cmpq %r13, %rdi
	jne .Linner2

	# Next i
	addq $1, %r11
	jmp .Louter

.Lend:
	popq %r11
	popq %r10
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.section .rodata
.LC1:
	.quad 0

	.section .note.GNU-stack,"",@progbits

	.size atax, .Lend - atax

