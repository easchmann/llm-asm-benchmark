	.text
	.globl trmm
	.type trmm, @function
trmm:
	# System V x86-64 calling convention:
	# %rdi = m
	# %rsi = n
	# %xmm0 = alpha
	# %rdx = A
	# %rcx = B

	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %rbp

	# Save alpha to stack (we need it later)
	movapd %xmm0, (%rsp)

	movq %rdi, %r12       # m
	movq %rsi, %r13       # n
	movq %rdx, %r14       # A
	movq %rcx, %r15       # B

	movq $0, %rax         # i = 0

.Louter:
	cmpq %r12, %rax
	jge .Ldone

	# i is in %rax
	movq $0, %rdi         # j = 0

.Lj:
	cmpq %r13, %rdi
	jge .Lnext_i

	# j is in %rdi
	# Compute B[i*n + j]
	# offset = i * n + j
	movq %rax, %r8
	imulq %r13, %r8       # r8 = i * n
	addq %rdi, %r8        # r8 = i * n + j

	movsd (%r15,%r8,8), %xmm1   # xmm1 = B[i][j]

	# k loop
	movq %rax, %r9
	addq $1, %r9          # k = i + 1

.Lk:
	cmpq %r12, %r9
	jge .Lend_k

	# k is in %r9
	# A[k*m + i]
	movq %r9, %r10
	imulq %r12, %r10      # r10 = k * m
	addq %rax, %r10       # r10 = k * m + i
	movsd (%r14,%r10,8), %xmm2  # xmm2 = A[k][i]

	# B[k*n + j]
	movq %r9, %r11
	imulq %r13, %r11      # r11 = k * n
	addq %rdi, %r11       # r11 = k * n + j
	movsd (%r15,%r11,8), %xmm3  # xmm3 = B[k][j]

	# xmm1 += xmm2 * xmm3
	mulsd %xmm3, %xmm2    # xmm2 = A[k][i] * B[k][j]
	addsd %xmm2, %xmm1    # xmm1 += product

	addq $1, %r9          # k++
	jmp .Lk

.Lend_k:
	# Multiply by alpha
	mulsd (%rsp), %xmm1   # xmm1 *= alpha
	movsd %xmm1, (%r15,%r8,8)  # B[i*n + j] = xmm1

	addq $1, %rdi         # j++
	jmp .Lj

.Lnext_i:
	addq $1, %rax         # i++
	jmp .Louter

.Ldone:
	# Restore
	popl %rbp
	popl %r15
	popl %r14
	popl %r13
	popl %r12
	popl %rbx

	ret

	.size trmm, .-trmm

	.section .note.GNU-stack,"",@progbits
