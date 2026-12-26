	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	# System V x86-64 calling convention:
	# rdi  = n
	# xmm0 = alpha
	# xmm1 = beta
	# rdx  = A
	# rcx  = B
	# r8   = tmp
	# r9   = x
	# [rsp+8] = y

	# Prologue
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	push	%r10
	push	%r11

	# At entry, y was at [rsp+8].
	# After 8 pushes (rbp, rbx, r12, r13, r14, r15, r10, r11), rsp decreased by 64.
	# So y is now at [rsp + 64 + 8] = [rsp + 72] = 0x48(%rsp)
	mov	0x48(%rsp), %r10   # r10 = y

	# Save arguments to local registers
	mov	%rdi, %r12          # r12 = n
	mov	%rdx, %r13          # r13 = A
	mov	%rcx, %r14          # r14 = B
	mov	%r8, %r15           # r15 = tmp
	mov	%r9, %rbx           # rbx = x

	# Save alpha and beta
	movsd	%xmm0, %xmm6       # xmm6 = alpha
	movsd	%xmm1, %xmm7       # xmm7 = beta

	# Set up for outer loop
	# r11 = i (loop counter)
	mov	$0, %r11             # i = 0

.Louter_loop:
	cmp	%r12, %r11
	jge	.Lend_outer

	# Precompute row offset in bytes: i * n * 8
	# rax = i * n (element index)
	mov	%r11, %rax
	imul	%r12, %rax         # rax = i * n
	# Scale to bytes
	salq	$3, %rax            # rax = i * n * 8

	# tmp[i] = 0.0
	vxorpd	%xmm2, %xmm2, %xmm2
	movsd	%xmm2, 0(%r15, %r11, 8)   # tmp[i] = 0

	# y[i] = 0.0
	movsd	%xmm2, 0(%r10, %r11, 8)   # y[i] = 0

	# Inner loop: for j = 0 to n-1
	mov	$0, %r8              # j = 0

.Linner_loop:
	cmp	%r12, %r8
	jge	.Lend_inner

	# Load x[j]
	movsd	(%rbx, %r8, 8), %xmm0    # xmm0 = x[j]

	# A[i*n + j] is at r13 + rax + j*8
	movsd	(%r13, %rax, 1), %xmm1
	# But we need to add j*8, so:
	# Actually, let's compute the address properly
	# A[i*n+j] = r13 + (i*n + j) * 8 = r13 + i*n*8 + j*8 = r13 + rax + r8*8
	# Use lea or direct addressing with scaled index
	# Let's reload using proper addressing:
	mov	%r13, %rcx
	add	%rax, %rcx
	add	%r8, %rcx      # No, this is wrong. r8 is in elements, not bytes
	# Let me fix: j*8 bytes
	# Simpler: use movsd with base + index*scale
	# A[i*n+j]: base = r13, index = r8, scale = 8, plus displacement rax
	movsd	(%r13, %r8, 8), %xmm1
	# But that's wrong because we need to add rax (which is i*n*8)
	# Correct: movsd doesn't support two indices. Use lea.
	# Let me redo:
	# address = r13 + rax + r8*8
	# We can do: lea (%r13, %r8, 8), %rcx ; add %rax, %rcx ; movsd (%rcx), %xmm1
	lea	(%r13, %r8, 8), %rcx
	add	%rax, %rcx
	movsd	(%rcx), %xmm1          # xmm1 = A[i*n+j]

	# Multiply and add to tmp[i]
	vmulsd	%xmm0, %xmm1, %xmm1   # xmm1 = A[i*n+j] * x[j]

	# Load current tmp[i]
	movsd	(%r15, %r11, 8), %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1   # xmm1 = tmp[i] + A[i*n+j]*x[j]
	movsd	%xmm1, (%r15, %r11, 8) # tmp[i] = xmm1

	# B[i*n+j] = r14 + rax + r8*8
	lea	(%r14, %r8, 8), %rcx
	add	%rax, %rcx
	movsd	(%rcx), %xmm2          # xmm2 = B[i*n+j]

	# Multiply by x[j]
	vmulsd	%xmm0, %xmm2, %xmm2   # xmm2 = B[i*n+j] * x[j]

	# Load current y[i]
	movsd	(%r10, %r11, 8), %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2   # xmm2 = y[i] + B[i*n+j]*x[j]
	movsd	%xmm2, (%r10, %r11, 8) # y[i] = xmm2

	# Increment j
	inc	%r8
	jmp	.Linner_loop

.Lend_inner:
	# After inner loop:
	# y[i] = alpha * tmp[i] + beta * y[i]

	movsd	(%r15, %r11, 8), %xmm0   # xmm0 = tmp[i]
	vmulsd	%xmm6, %xmm0, %xmm0     # xmm0 = alpha * tmp[i]

	movsd	(%r10, %r11, 8), %xmm1   # xmm1 = y[i]
	vmulsd	%xmm7, %xmm1, %xmm1     # xmm1 = beta * y[i]

	vaddsd	%xmm1, %xmm0, %xmm0     # xmm0 = alpha*tmp[i] + beta*y[i]
	movsd	%xmm0, (%r10, %r11, 8)   # y[i] = xmm0

	# Increment i
	inc	%r11
	jmp	.Louter_loop

.Lend_outer:
	# Epilogue
	pop	%r11
	pop	%r10
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.size	gesummv, .-gesummv

	.section .note.GNU-stack,"",@progbits
