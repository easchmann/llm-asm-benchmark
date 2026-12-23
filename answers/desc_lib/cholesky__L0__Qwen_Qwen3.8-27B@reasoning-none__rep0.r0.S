	.text
	.globl cholesky
	.type cholesky, @function
cholesky:
	# System V ABI: rdi = n, rsi = A
	# We will use:
	#   rbx = n
	#   r12 = A (pointer)
	#   r8 = current j
	#   r9 = i or k (inner loop counter)
	#   r10 = temp index
	#   xmm0, xmm1, xmm2, xmm3, xmm4, xmm5, xmm6, xmm7 for floating point
	#
	# We need to save callee-saved registers: rbx, r12-r15, rbp, r14, r15
	# Actually let's just save what we use.
	# We'll use: rbx (n), r12 (A), r8 (j), r9 (k/i), r10 (temp)
	# Save rbx, r12, r14, r15 (r14 and r15 might be used)
	# Let's use:
	#   rbx = n
	#   r12 = A
	#   r8 = j
	#   r9 = k or i
	#   r14 = row pointer for i (A + i*n)
	#   r15 = row pointer for j (A + j*n)

	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r14
	pushq %r15

	movq %rdi, %rbx      # n
	movq %rsi, %r12      # A

	# j = 0
	movq $0, %r8

.Louter_loop:
	# if j >= n, exit
	cmpq %rbx, %r8
	jge .Ldone

	# j*n
	imulq %rbx, %r8       # r8 = j * n
	addq %r12, %r8        # r8 = A + j*n (pointer to row j)
	movq %r8, %r15        # r15 = A + j*n

	# d = A[j*n + j]
	# A[j*n + j] is at A + j*n + j
	# We have r15 = A + j*n, so A[j*n+j] is at r15 + j*8
	movq %r8, %r10        # r10 = j (saved before we clobber)
	# Actually r8 was j*n, let's recompute
	# Let me redo this more carefully

	# r8 = j
	# Compute j*n in r10
	movq %r8, %r10
	imulq %rbx, %r10      # r10 = j*n
	leaq (%r12, %r10), %r15   # r15 = A + j*n

	# d = A[j*n + j] = A[r15 + j*8]
	# j*8: 
	shlq $3, %r10         # r10 = j*8 (wait, r10 was j*n, not j)
	# Oops, let me be more careful

	# Let me restart the register allocation:
	# r8 = j
	# r10 = j * n (offset in elements)
	# r15 = A + j*n (base pointer for row j)
	# r9 = k or i

	# At start of outer loop:
	movq %r8, %r10
	imulq %rbx, %r10      # r10 = j*n
	leaq (%r12, %r10), %r15   # r15 = A + j*n

	# d = A[j*n + j]
	# Element j in row j: offset j*8 from r15
	# We need j*8. Let's compute it.
	movq %r8, %r10        # r10 = j
	shlq $3, %r10         # r10 = j*8
	leaq (%r15, %r10), %r10   # r10 = A + j*n + j*8
	movsd (%r10), %xmm0   # xmm0 = d = A[j*n+j]

	# for k = 0; k < j; k++
	#   d -= A[j*n+k] * A[j*n+k]
	movq $0, %r9          # r9 = k

.Linner_diag_loop:
	cmpq %r8, %r9
	jge .Lafter_diag_loop

	# A[j*n + k]
	# offset k*8 from r15
	movq %r9, %r10
	shlq $3, %r10
	leaq (%r15, %r10), %r10
	movsd (%r10), %xmm1   # xmm1 = A[j*n+k]
	mulsd %xmm1, %xmm1    # xmm1 = A[j*n+k]^2
	subsd %xmm1, %xmm0    # d -= A[j*n+k]^2

	incq %r9
	jmp .Linner_diag_loop

.Lafter_diag_loop:
	# if (!(d > 0.0)) return j + 1
	ucomisd $0.0, %xmm0
	jbe .Lfail           # if d <= 0.0 (or NaN), fail

	# d = sqrt(d)
	sqrtsd %xmm0, %xmm0

	# A[j*n + j] = d
	movsd %xmm0, (%r10)  # r10 was last A[j*n+k]... wait, r10 might be stale
	# Let me recompute: A[j*n+j] is at r15 + j*8
	movq %r8, %r10
	shlq $3, %r10
	leaq (%r15, %r10), %r10
	movsd %xmm0, (%r10)

	# for i = j+1; i < n; i++
	movq %r8, %r9
	addq $1, %r9         # r9 = i = j+1

.Louter_inner_loop:
	cmpq %rbx, %r9
	jge .Lend_inner

	# i*n
	movq %r9, %r10
	imulq %rbx, %r10     # r10 = i*n
	leaq (%r12, %r10), %r14   # r14 = A + i*n (row i base)

	# s = A[i*n + j]
	# offset j*8 from r14
	movq %r8, %r10
	shlq $3, %r10
	leaq (%r14, %r10), %r10
	movsd (%r10), %xmm2  # xmm2 = s = A[i*n+j]

	# for k = 0; k < j; k++
	#   s -= A[i*n+k] * A[j*n+k]
	movq $0, %r11        # r11 = k

.Linner_inner_loop:
	cmpq %r8, %r11
	jge .Lafter_inner_inner

	# A[i*n + k]
	movq %r11, %r10
	shlq $3, %r10
	leaq (%r14, %r10), %r10
	movsd (%r10), %xmm3   # xmm3 = A[i*n+k]

	# A[j*n + k]
	movq %r11, %r10
	shlq $3, %r10
	leaq (%r15, %r10), %r10
	movsd (%r10), %xmm4   # xmm4 = A[j*n+k]

	mulsd %xmm4, %xmm3    # xmm3 = A[i*n+k] * A[j*n+k]
	subsd %xmm3, %xmm2    # s -= ...

	incq %r11
	jmp .Linner_inner_loop

.Lafter_inner_inner:
	# A[i*n + j] = s / d
	# s is in xmm2, d is in xmm0
	divsd %xmm0, %xmm2    # xmm2 = s / d

	# Store back to A[i*n+j]
	movq %r8, %r10
	shlq $3, %r10
	leaq (%r14, %r10), %r10
	movsd %xmm2, (%r10)

	incq %r9
	jmp .Louter_inner_loop

.Lend_inner:
	# j++
	incq %r8
	jmp .Louter_loop

.Lfail:
	# return j + 1
	leaq 1(%r8), %rax
	jmp .Lcleanup

.Ldone:
	# return 0
	xorl %eax, %eax

.Lcleanup:
	popq %r15
	popq %r14
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size cholesky, .-cholesky

	.section .note.GNU-stack,"",@progbits
