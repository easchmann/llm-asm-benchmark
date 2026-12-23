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
	vmovsd	%xmm0, %xmm6       # xmm6 = alpha
	vmovsd	%xmm1, %xmm7       # xmm7 = beta

	# Set up for outer loop
	# r11 = i (loop counter)
	mov	$0, %r11             # i = 0

.Louter_loop:
	cmp	%r12, %r11
	jge	.Lend_outer

	# Precompute row offset: i * n
	# rax = i * n (element index)
	mov	%r11, %rax
	imul	%r12, %rax         # rax = i * n

	# tmp[i] = 0.0
	vxorpd	%xmm2, %xmm2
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

	# Compute A[i*n + j] address: r13 + (rax + r8) * 8
	# = r13 + rax*8 + r8*8
	lea	(%r13, %rax, 8), %rcx
	add	%r8, %rcx
	# rcx is now r13 + rax*8, then add r8*8? No.
	# Actually: A[i*n+j] is at offset (i*n+j)*8 from r13.
	# (i*n+j)*8 = rax*8 + r8*8
	# So: r13 + rax*8 + r8*8
	# Let me compute differently:
	# lea gives r13 + rax*8, then I need to add r8*8.
	# But lea only does one multiplication.
	# Let me use: 
	#   lea (%r13, %rax, 8), %rcx   -> rcx = r13 + rax*8
	#   Then add r8*8:
	#   lea (%rcx, %r8, 8), %rcx    -> rcx = rcx + r8*8
	# That works.
	
	lea	(%r13, %rax, 8), %rcx
	lea	(%rcx, %r8, 8), %rcx   # rcx = &A[i*n+j]
	
	# Load A[i*n + j]
	movsd	(%rcx), %xmm1          # xmm1 = A[i*n+j]
	
	# Multiply and add to tmp[i]
	vmulsd	%xmm0, %xmm1, %xmm1   # xmm1 = A[i*n+j] * x[j]
	
	# tmp[i] is in tmp + i*8
	# Load current tmp[i]
	movsd	(%r15, %r11, 8), %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1   # xmm1 = tmp[i] + A[i*n+j]*x[j]
	movsd	%xmm1, (%r15, %r11, 8) # tmp[i] = xmm1
	
	# Now for B[i*n + j]
	# B[i*n+j] is at r14 + (i*n+j)*8 = r14 + rax*8 + r8*8
	lea	(%r14, %rax, 8), %rcx
	lea	(%rcx, %r8, 8), %rcx   # rcx = &B[i*n+j]
	
	# Load B[i*n + j]
	movsd	(%rcx), %xmm2          # xmm2 = B[i*n+j]
	
	# Multiply by x[j] (xmm0 still has x[j])
	vmulsd	%xmm0, %xmm2, %xmm2   # xmm2 = B[i*n+j] * x[j]
	
	# y[i] is in y + i*8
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
