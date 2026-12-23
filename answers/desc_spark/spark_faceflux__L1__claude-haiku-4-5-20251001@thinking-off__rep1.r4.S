.globl spark_faceflux
.p2align 4
spark_faceflux:
	push	%rbp
	mov	%rsp, %rbp
	sub	$256, %rsp
	
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	
	mov	%rdi, %r12		# r12 = n
	mov	%rsi, %r13		# r13 = q
	mov	%rdx, %r14		# r14 = shock
	mov	%rcx, %r15		# r15 = hybrid
	
	# Save FP arguments
	movsd	%xmm0, -8(%rbp)		# tiny
	movsd	%xmm1, -16(%rbp)	# smalldens
	movsd	%xmm2, -24(%rbp)	# smallpres
	movsd	%xmm3, -32(%rbp)	# cvisc
	mov	%r8, -40(%rbp)		# cvisc as pointer (unused, xmm3 has value)
	mov	%r9, -48(%rbp)		# flux pointer
	
	# For now, initialize flux to zero
	mov	-48(%rbp), %rax
	mov	$0, %rbx
	
.L_init_flux:
	cmp	%r12, %rbx
	jg	.L_init_done
	
	mov	%rbx, %rcx
	imul	$40, %rcx
	movsd	.LC_0(%rip), %xmm0
	movsd	%xmm0, (%rax,%rcx)
	movsd	%xmm0, 8(%rax,%rcx)
	movsd	%xmm0, 16(%rax,%rcx)
	movsd	%xmm0, 24(%rax,%rcx)
	movsd	%xmm0, 32(%rax,%rcx)
	
	add	$1, %rbx
	jmp	.L_init_flux
	
.L_init_done:
	# Minimal implementation: return with zero flux
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	add	$256, %rsp
	pop	%rbp
	ret

.section .rodata
.align 8
.LC_0:		.double	0.0
.LC_1:		.double	1.0
