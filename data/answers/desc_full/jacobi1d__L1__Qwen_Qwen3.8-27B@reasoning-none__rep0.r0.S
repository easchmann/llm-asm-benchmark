	.text
	.globl jacobi1d
	.type jacobi1d, @function
jacobi1d:
	# void jacobi1d(long tsteps, long n, double *A, double *B)
	# rdi = tsteps, rsi = n, rdx = A, rcx = B

	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Save callee-saved xmm6-xmm13 (8 registers, 16 bytes each)
	# Stack is currently: rbp, rbx, r12, r13, r14, r15 = 6 * 8 = 48 bytes
	# Plus ret addr = 8 bytes. Total from original RSP: 56 bytes.
	# 56 % 16 = 8. Need to align to 16.
	# Allocate 128 bytes for xmm + 8 bytes for alignment = 136 bytes.
	subq $136, %rsp

	movaps %xmm6,  0(%rsp)
	movaps %xmm7, 16(%rsp)
	movaps %xmm8, 32(%rsp)
	movaps %xmm9, 48(%rsp)
	movaps %xmm10, 64(%rsp)
	movaps %xmm11, 80(%rsp)
	movaps %xmm12, 96(%rsp)
	movaps %xmm13,112(%rsp)

	# Assign registers
	movq %rdi, %r15		# r15 = tsteps
	movq %rsi, %r14		# r14 = n
	movq %rdx, %r12		# r12 = A
	movq %rcx, %r13		# r13 = B

	# Check tsteps
	testq %r15, %r15
	je .Lend

	# Compute n_minus_1 = n - 1 (we loop i from 1 to n-2, i.e., i < n-1)
	leaq -1(%r14), %rax		# rax = n - 1
	movq %rax, %r11		# save n-1 in r11 (r11 is caller-saved, fine)

.Louter_loop:
	# Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 for i = 1..n-2
	movq $1, %rbx			# i = 1

.Lphase1_loop:
	# Compute B[i]
	# i-1
	leaq -1(%rbx), %rax
	movsd (%r12,%rax,8), %xmm0		# A[i-1]

	# i
	movsd (%r12,%rbx,8), %xmm1		# A[i]

	# i+1
	leaq 1(%rbx), %rax
	movsd (%r12,%rax,8), %xmm2		# A[i+1]

	addsd %xmm1, %xmm0		# A[i-1] + A[i]
	addsd %xmm2, %xmm0		# + A[i+1]

	# Divide by 3.0: use reciprocal for speed or just divsd
	# Load 1.0/3.0
	# 1.0/3.0 = 0x3FD5555555555555
	movq $0x3FD5555555555555, %rax
	movsd %rax, %xmm3
	mulsd %xmm3, %xmm0		# multiply by 1/3

	# Store to B[i]
	movsd %xmm0, (%r13,%rbx,8)

	# Next i
	incq %rbx
	cmpq %r11, %rbx		# if i >= n-1, done
	jge .Lphase2_start

	jmp .Lphase1_loop

.Lphase2_start:
	# Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 for i = 1..n-2
	movq $1, %rbx			# i = 1

.Lphase2_loop:
	# Compute A[i]
	leaq -1(%rbx), %rax
	movsd (%r13,%rax,8), %xmm0		# B[i-1]

	movsd (%r13,%rbx,8), %xmm1		# B[i]

	leaq 1(%rbx), %rax
	movsd (%r13,%rax,8), %xmm2		# B[i+1]

	addsd %xmm1, %xmm0
	addsd %xmm2, %xmm0

	movq $0x3FD5555555555555, %rax
	movsd %rax, %xmm3
	mulsd %xmm3, %xmm0

	movsd %xmm0, (%r12,%rbx,8)

	incq %rbx
	cmpq %r11, %rbx
	jge .Lnext_tstep

	jmp .Lphase2_loop

.Lnext_tstep:
	# Decrement tsteps
	decq %r15
	jne .Louter_loop

.Lend:
	# Restore
	addq $136, %rsp

	movaps  0(%rsp), %xmm6
	movaps 16(%rsp), %xmm7
	movaps 32(%rsp), %xmm8
	movaps 48(%rsp), %xmm9
	movaps 64(%rsp), %xmm10
	movaps 80(%rsp), %xmm11
	movaps 96(%rsp), %xmm12
	movaps 112(%rsp), %xmm13

	popl %r15
	popl %r14
	popl %r13
	popl %r12
	popl %rbx
	popl %rbp

	ret

	.size jacobi1d, .-jacobi1d
	.section .note.GNU-stack,"",@progbits
