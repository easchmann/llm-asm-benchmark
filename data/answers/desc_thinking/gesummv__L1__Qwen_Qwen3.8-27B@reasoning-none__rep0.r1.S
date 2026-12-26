	.text
	.globl gesummv
	.type gesummv, @function

gesummv:
	# Arguments (System V AMD64):
	# rdi = n
	# xmm0 = alpha
	# xmm1 = beta
	# rdx = A
	# rsi = B
	# r8  = tmp
	# r9  = x
	# [rsp+8] = y (7th arg on stack, since rsp points to return address on entry)

	# Save callee-saved registers
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %rbp
	pushq %r10
	pushq %r11

	# After these pushes, rsp has moved by 8*8 = 64 bytes
	# On entry, [rsp_orig+8] = y, where rsp_orig is the stack pointer at function entry
	# After 8 pushes, rsp_new = rsp_orig - 64
	# So y is at [rsp_new + 64 + 8] = [rsp_new + 72]? Let me recalculate.
	# At function entry: rsp = R, [R] = return addr, [R+8] = y
	# After pushq %rbx: rsp = R-8
	# After pushq %r12: rsp = R-16
	# After pushq %r13: rsp = R-24
	# After pushq %r14: rsp = R-32
	# After pushq %r15: rsp = R-40
	# After pushq %rbp: rsp = R-48
	# After pushq %r10: rsp = R-56
	# After pushq %r11: rsp = R-64
	# y was at [R+8], so now y is at [rsp+64+8] = [rsp+72]

	movq 72(%rsp), %r10   # y pointer
	movq %rdi, %r11       # n
	movq %rdx, %r12       # A
	movq %rsi, %r13       # B
	movq %r8, %r14        # tmp
	movq %r9, %r15        # x

	# Save alpha and beta to xmm registers (they're in xmm0 and xmm1, which are caller-saved)
	movsd %xmm0, %xmm2    # alpha -> xmm2
	movsd %xmm1, %xmm3    # beta -> xmm3

	testq %r11, %r11
	jz .Ldone

	# Outer loop over rows i = 0 to n-1
	movq $0, %rcx         # i

.Louter_loop:
	cmpq %r11, %rcx
	jge .Ldone

	# Compute row_offset = i * n * 8 (bytes)
	movq %rcx, %rax
	imulq %r11, %rax      # rax = i * n
	salq $3, %rax         # rax = i * n * 8 (byte offset)

	# Pointers to row i of A and B
	lea (%r12, %rax), %rdi   # &A[i*n]
	lea (%r13, %rax), %rsi   # &B[i*n]

	# Initialize accumulators
	movsd $0.0, %xmm4      # acc_tmp = 0.0
	movsd $0.0, %xmm5      # acc_y = 0.0

	# Inner loop over columns j = 0 to n-1
	movq $0, %r8           # j

.Linner_loop:
	cmpq %r11, %r8
	jge .Linner_done

	# Load A[i][j], B[i][j], x[j]
	movsd (%rdi, %r8, 8), %xmm0   # A[i][j]
	movsd (%rsi, %r8, 8), %xmm1   # B[i][j]
	movsd (%r15, %r8, 8), %xmm6   # x[j]

	# acc_tmp += A[i][j] * x[j]
	mulsd %xmm6, %xmm0
	addsd %xmm0, %xmm4

	# acc_y += B[i][j] * x[j]
	mulsd %xmm6, %xmm1
	addsd %xmm1, %xmm5

	incl %r8
	jmp .Linner_loop

.Linner_done:
	# Store tmp[i] = acc_tmp
	movq %rcx, %rax
	imulq %r11, %rax
	salq $3, %rax
	lea (%r14, %rax), %rax
	movsd %xmm4, (%rax)

	# Compute y[i] = alpha * acc_tmp + beta * acc_y
	# xmm2 = alpha, xmm3 = beta
	# acc_tmp in xmm4, acc_y in xmm5
	movsd %xmm4, %xmm0
	mulsd %xmm2, %xmm0     # alpha * acc_tmp
	movsd %xmm5, %xmm1
	mulsd %xmm3, %xmm1     # beta * acc_y
	addsd %xmm1, %xmm0     # result

	# Store y[i]
	movq %rcx, %rax
	imulq %r11, %rax
	salq $3, %rax
	lea (%r10, %rax), %rax
	movsd %xmm0, (%rax)

	incl %rcx
	jmp .Louter_loop

.Ldone:
	popq %r11
	popq %r10
	popq %rbp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size gesummv, .-gesummv
	.section .note.GNU-stack,"",@progbits
