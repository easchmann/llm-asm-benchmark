	.text
	.globl trmv
	.type trmv, @function

trmv:
	# System V ABI:
	# rdi = n
	# rsi = L
	# rdx = x
	# rcx = y

	# Check if n == 0 (though problem says n >= 1, be safe)
	cmpq $0, %rdi
	jle .Ldone

	# We'll iterate over each row i (0 to n-1)
	# For each row i, compute y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]

	# Use scalar approach for simplicity, or we could use SSE2.
	# Let's use a scalar loop first for correctness, then optimize with SSE2 if beneficial.
	# Given the triangular structure, each row has a different length, so SIMD might be tricky.
	# But we can still use SSE2 to process multiple elements.

	# Let's try a simple scalar implementation first:
	# for i in 0..n-1:
	#   sum = 0.0
	#   for j in 0..i:
	#     sum += L[i*n+j] * x[j]
	#   y[i] = sum

	movq %rdi, %r8          # save n in r8
	movq %rsi, %r9          # save L base in r9
	movq %rdx, %r10         # save x base in r10
	movq %rcx, %r11         # save y base in r11

	movq $0, %rax           # i = 0

.Lrow_loop:
	cmpq %r8, %rax
	jge .Ldone

	# For row i, compute y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]
	movq %rax, %rbx         # j = 0
	movsd $0.0, %xmm0      # sum = 0.0

	# L[i*n] is at r9 + i*n*8
	movq %r8, %rcx          # rcx = n
	imulq %rax, %rcx        # rcx = i * n
	leaq (%r9,%rcx,8), %r12  # r12 = &L[i*n]

	movsd (%r10), %xmm1     # x[0] in xmm1
	mulsd (%r12), %xmm1     # xmm1 = L[i*n+0] * x[0]
	addsd %xmm1, %xmm0      # sum += L[i*n+0]*x[0]

	# Now iterate j from 1 to i
	movq $1, %rbx
	movsd %rax, %xmm2       # convert i to double? No, just compare as integer.
	
	cmpq %rax, %rbx
	jge .Lstore_row         # if i == 0, skip inner loop

.Linner_loop:
	cmpq %rax, %rbx
	jge .Lstore_row

	# j is in rbx
	# L[i*n+j] is at r12 + j*8
	# x[j] is at r10 + j*8

	movsd (%r10,%rbx,8), %xmm1   # x[j]
	mulsd (%r12,%rbx,8), %xmm1   # L[i*n+j] * x[j]
	addsd %xmm1, %xmm0            # sum += L[i*n+j]*x[j]

	incq %rbx
	jmp .Linner_loop

.Lstore_row:
	movsd %xmm0, (%r11,%rax,8)   # y[i] = sum

	incq %rax
	jmp .Lrow_loop

.Ldone:
	ret

	.size trmv, .-trmv
