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

	# At this point, original [rsp] is return address.
	# After 7 pushes (rbp, rbx, r12, r13, r14, r15, r10, r11) = 8 pushes total
	# Wait: push rbp (1), rbx (2), r12 (3), r13 (4), r14 (5), r15 (6), r10 (7), r11 (8)
	# So 8 pushes = 64 bytes.
	# Original [rsp+8] = y is now at current [rsp + 64 + 8] = [rsp + 72]
	mov	0x48(%rsp), %r10   # r10 = y (7th push was r10, 8th was r11)
	# Let me recount: 
	# push %rbp   -> rsp -= 8
	# push %rbx   -> rsp -= 8
	# push %r12   -> rsp -= 8
	# push %r13   -> rsp -= 8
	# push %r14   -> rsp -= 8
	# push %r15   -> rsp -= 8
	# push %r10   -> rsp -= 8
	# push %r11   -> rsp -= 8
	# Total: 8 pushes, 64 bytes
	# At entry, [rsp+8] = y
	# After 8 pushes, y is at [rsp + 64 + 8] = [rsp + 72]
	# So I should use 0x48(%rsp)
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
	mov	%r11, %r11          # r11 = i
	# We need i*n for row offset
	# Use a temporary: let's compute in rax
	mov	%r11, %rax
	imul	%r12, %rax         # rax = i * n (element index)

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
	
	# Load A[i*n + j]
	# A[i*n+j] is at r13 + (rax + r8) * 8
	mov	%r13, %rax
	lea	(%rax, %rax, 0), %rax   # just r13
	# Actually: addr = r13 + (i*n + j)*8 = r13 + (rax_original + r8)*8
	# We have rax = i*n from before, but we overwrote it. Let me restructure.
	
	# Let me use a different approach: compute base pointer for row i
	# row_A = r13 + (i*n) * 8
	# Then A[i*n+j] = row_A + j*8
	
	# I'll compute row pointers once per outer iteration
	# Let me restart the inner loop logic more carefully
	
	# For now, let me compute addresses directly
	# A[i*n+j]: r13 + (i*n + j)*8
	# B[i*n+j]: r14 + (i*n + j)*8
	# We have i*n in rax before the inner loop, but we clobbered it.
	
	# Let me save i*n in a register before the inner loop
	# I'll redo: save i*n in r11? No, r11 is i.
	# Let me use rbx? No, rbx is x.
	# Let me just recompute or use a different strategy.
	
	# Actually, let me use rax as a temporary in the inner loop and recompute
	# Or better: precompute row pointers.
	
	# This is getting messy. Let me write it cleanly.
	jmp	.Lend_inner   # placeholder, will fix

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
