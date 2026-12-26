	.text
	.globl cholesky
	.type cholesky, @function
cholesky:
	# System V ABI: rdi = n, rsi = A
	# Save callee-saved registers we will use: rbx, r12, r13, r14, r15, rbp
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	movq %rdi, %r12      # r12 = n
	movq %rsi, %r13      # r13 = A (base pointer)

	# j = 0
	movq $0, %r14

.Louter_loop:
	# if j >= n, exit
	cmpq %r12, %r14
	jge .Ldone

	# Compute row j base: A + j*n
	# r14 = j
	movq %r14, %r15
	imulq %r12, %r15     # r15 = j*n
	leaq (%r13, %r15), %r15   # r15 = A + j*n (row j base)

	# d = A[j*n + j]
	# A[j*n+j] is at r15 + j*8
	movq %r14, %r15
	shlq $3, %r15         # r15 = j*8
	leaq 8(%r13, %r14, 8), %rax  # Not right, let's redo
	# Actually: A + j*n + j = A + j*(n) + j
	# Let's compute address: r13 + (j*n + j)*8
	movq %r14, %rax
	imulq %r12, %rax     # rax = j*n
	addq %r14, %rax      # rax = j*n + j
	shlq $3, %rax        # rax = (j*n+j)*8
	leaq (%r13, %rax), %rax   # rax = &A[j*n+j]
	movsd (%rax), %xmm0   # xmm0 = d = A[j*n+j]

	# for k = 0; k < j; k++
	#   d -= A[j*n+k] * A[j*n+k]
	movq $0, %r15          # r15 = k

.Linner_diag_loop:
	cmpq %r14, %r15
	jge .Lafter_diag_loop

	# A[j*n + k] address: A + (j*n + k)*8
	movq %r14, %rax
	imulq %r12, %rax     # rax = j*n
	addq %r15, %rax      # rax = j*n + k
	shlq $3, %rax        # rax = (j*n+k)*8
	leaq (%r13, %rax), %rax
	movsd (%rax), %xmm1   # xmm1 = A[j*n+k]
	mulsd %xmm1, %xmm1    # xmm1 = (A[j*n+k])^2
	subsd %xmm1, %xmm0    # d -= ...

	incq %r15
	jmp .Linner_diag_loop

.Lafter_diag_loop:
	# if (!(d > 0.0)) return j + 1
	# ucomisd compares: ucomisd src, dst -> dst - src
	# We want to check if d > 0.0, i.e., xmm0 > 0.0
	# ucomisd $0.0, %xmm0: compares xmm0 - 0.0
	# If xmm0 > 0, CF=0, ZF=0
	# If xmm0 <= 0 or NaN, CF=1 or ZF=1
	# jbe jumps if CF=1 or ZF=1, i.e., if NOT (xmm0 > 0)
	ucomisd $0.0, %xmm0
	jbe .Lfail

	# d = sqrt(d)
	sqrtsd %xmm0, %xmm0

	# Store d back to A[j*n+j]
	# Recompute address
	movq %r14, %rax
	imulq %r12, %rax
	addq %r14, %rax
	shlq $3, %rax
	leaq (%r13, %rax), %rax
	movsd %xmm0, (%rax)

	# Save d in xmm0 for use in inner loop
	# Now: for i = j+1; i < n; i++
	movq %r14, %r15
	addq $1, %r15         # r15 = i = j+1

.Louter_inner_loop:
	cmpq %r12, %r15
	jge .Lend_inner

	# r15 = i
	# Row i base: A + i*n
	movq %r15, %rax
	imulq %r12, %rax     # rax = i*n
	leaq (%r13, %rax), %rax   # rax = &A[i*n] (row i base)
	movq %rax, %r11      # Save row i base in r11

	# s = A[i*n + j]
	# Address: r13 + (i*n + j)*8
	movq %r15, %rax
	imulq %r12, %rax
	addq %r14, %rax
	shlq $3, %rax
	leaq (%r13, %rax), %rax
	movsd (%rax), %xmm2  # xmm2 = s

	# for k = 0; k < j; k++
	#   s -= A[i*n+k] * A[j*n+k]
	movq $0, %r10        # r10 = k

.Linner_inner_loop:
	cmpq %r14, %r10
	jge .Lafter_inner_inner

	# A[i*n + k]
	movq %r15, %rax
	imulq %r12, %rax
	addq %r10, %rax
	shlq $3, %rax
	leaq (%r13, %rax), %rax
	movsd (%rax), %xmm3  # xmm3 = A[i*n+k]

	# A[j*n + k]
	movq %r14, %rax
	imulq %r12, %rax
	addq %r10, %rax
	shlq $3, %rax
	leaq (%r13, %rax), %rax
	movsd (%rax), %xmm4  # xmm4 = A[j*n+k]

	mulsd %xmm4, %xmm3   # xmm3 = A[i*n+k] * A[j*n+k]
	subsd %xmm3, %xmm2   # s -= ...

	incq %r10
	jmp .Linner_inner_loop

.Lafter_inner_inner:
	# A[i*n + j] = s / d
	divsd %xmm0, %xmm2   # xmm2 = s / d

	# Store back to A[i*n + j]
	movq %r15, %rax
	imulq %r12, %rax
	addq %r14, %rax
	shlq $3, %rax
	leaq (%r13, %rax), %rax
	movsd %xmm2, (%rax)

	incq %r15
	jmp .Louter_inner_loop

.Lend_inner:
	incq %r14
	jmp .Louter_loop

.Lfail:
	# return j + 1
	leaq 1(%r14), %rax
	jmp .Lcleanup

.Ldone:
	# return 0
	xorl %eax, %eax

.Lcleanup:
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size cholesky, .-cholesky

	.section .note.GNU-stack,"",@progbits
