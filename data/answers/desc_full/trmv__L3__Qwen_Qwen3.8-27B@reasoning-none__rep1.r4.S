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

	# Save callee-saved registers we will use: rbx, r12
	pushq %rbx
	pushq %r12

	# Save registers (we'll use r8-r11 as scratch, which are caller-saved)
	movq %rdi, %r8          # r8 = n
	movq %rsi, %r9          # r9 = L
	movq %rdx, %r10         # r10 = x
	movq %rcx, %r11         # r11 = y

	movq $0, %rax           # rax = i

.Lrow_loop:
	cmpq %r8, %rax
	jge .Ldone

	# For row i, compute y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]
	movsd .Lzero_double, %xmm0       # sum = 0.0

	# Compute base of row i: L[i*n]
	movq %r8, %rcx          # rcx = n
	imulq %rax, %rcx        # rcx = i * n
	leaq (%r9,%rcx,8), %r12 # r12 = &L[i*n]

	# Inner loop: j from 0 to i
	movq $0, %rbx           # rbx = j

.Linner_loop:
	cmpq %rax, %rbx
	jg .Lstore_row

	# L[i*n + j] is at r12 + j*8
	# x[j] is at r10 + j*8
	movsd (%r10,%rbx,8), %xmm1      # xmm1 = x[j]
	mulsd (%r12,%rbx,8), %xmm1      # xmm1 = L[i*n+j] * x[j]
	addsd %xmm1, %xmm0              # sum += L[i*n+j]*x[j]

	incq %rbx
	jmp .Linner_loop

.Lstore_row:
	movsd %xmm0, (%r11,%rax,8)      # y[i] = sum

	incq %rax
	jmp .Lrow_loop

.Ldone:
	# Restore callee-saved registers
	popq %r12
	popq %rbx
	ret

	.size trmv, .-trmv

.Lzero_double:
	.quad 0
