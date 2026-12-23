	.text
	.globl jacobi1d
	.type jacobi1d, @function

	jacobi1d:
	# void jacobi1d(long tsteps, long n, double *A, double *B)
	# rdi = tsteps
	# rsi = n
	# rdx = A
	# rcx = B

	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	movq %rdx, %r12   # r12 = A
	movq %rcx, %r13   # r13 = B

	# Interior count: n - 2
	movq %rsi, %r14
	subq $2, %r14

	# If r14 <= 0, just return (though n >= 3, be safe)
	cmpq $0, %r14
	jle .Ldone

	movq %rdi, %r15   # r15 = tsteps counter

.Ltstep_loop:
	# --- Sweep 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i = 1..n-2 ---
	movq $1, %rbx      # i = 1

.Lsweep1:
	# Load A[i-1], A[i], A[i+1]
	leaq -8(%r12,%rbx,8), %rax    # &A[i-1]
	movsd (%rax), %xmm1

	leaq (%r12,%rbx,8), %rax      # &A[i]
	movsd (%rax), %xmm2

	leaq 8(%r12,%rbx,8), %rax     # &A[i+1]
	movsd (%rax), %xmm3

	# Sum
	addsd %xmm2, %xmm1
	addsd %xmm3, %xmm1

	# Multiply by 1/3
	mulsd .Ldiv3, %xmm1

	# Store to B[i]
	leaq (%r13,%rbx,8), %rax
	movsd %xmm1, (%rax)

	incl %rbx
	cmpl %r14d, %ebx
	jle .Lsweep1

	# --- Sweep 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i = 1..n-2 ---
	movq $1, %rbx      # i = 1

.Lsweep2:
	# Load B[i-1], B[i], B[i+1]
	leaq -8(%r13,%rbx,8), %rax    # &B[i-1]
	movsd (%rax), %xmm1

	leaq (%r13,%rbx,8), %rax      # &B[i]
	movsd (%rax), %xmm2

	leaq 8(%r13,%rbx,8), %rax     # &B[i+1]
	movsd (%rax), %xmm3

	# Sum
	addsd %xmm2, %xmm1
	addsd %xmm3, %xmm1

	# Multiply by 1/3
	mulsd .Ldiv3, %xmm1

	# Store to A[i]
	leaq (%r12,%rbx,8), %rax
	movsd %xmm1, (%rax)

	incl %rbx
	cmpl %r14d, %ebx
	jle .Lsweep2

	# Decrement tsteps
	decq %r15
	cmpq $0, %r15
	jg .Ltstep_loop

.Ldone:
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.align 8
.Ldiv3:
	.long 0x55555555
	.long 0x3fd5

	.size jacobi1d, .-jacobi1d
