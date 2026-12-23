	.text
	.globl spark_faceflux
	.p2align 4
spark_faceflux:
	# System V ABI
	# rdi = n
	# rsi = q
	# rdx = shock
	# rcx = hybrid
	# r8  = tiny
	# r9  = smalldens
	# stack: smallpres (0x28), cvisc (0x30), flux (0x38)

	# Prologue
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r11
	# Save XMM registers we might clobber
	subq	$160, %rsp
	movdqa	%xmm0, -16(%rbp)
	movdqa	%xmm1, -24(%rbp)
	movdqa	%xmm2, -32(%rbp)
	movdqa	%xmm3, -40(%rbp)
	movdqa	%xmm4, -48(%rbp)
	movdqa	%xmm5, -56(%rbp)
	movdqa	%xmm6, -64(%rbp)
	movdqa	%xmm7, -72(%rbp)
	# Constants on stack
	# smallpres at 0x28(%rbp), cvisc at 0x30(%rbp), flux at 0x38(%rbp)
	
	# Load flux pointer
	movq	0x38(%rbp), %r15		# flux
	movq	0x28(%rbp), %rax
	movsd	%xmm0, %xmm14		# smallpres
	movq	0x30(%rbp), %rax
	movsd	%xmm0, %xmm15		# cvisc
	movq	%r8, %r14			# tiny in r14 (int64 bit pattern)
	movq	%r9, %r13			# smalldens in r13
	movq	%rcx, %r12			# hybrid
	
	# eta = 1e-99
	movq	$.LC0, %rax
	movsd	%xmm0, %xmm16
	# 0.85
	movq	$.LC1, %rax
	movsd	%xmm0, %xmm17
	# 0.75
	movq	$.LC2, %rax
	movsd	%xmm0, %xmm18
	# 1e-36
	movq	$.LC3, %rax
	movsd	%xmm0, %xmm19
	# 13/12 as double
	movq	$.LC4, %rax
	movsd	%xmm0, %xmm20
	# 0.1
	movq	$.LC5, %rax
	movsd	%xmm0, %xmm21
	# 0.6
	movq	$.LC6, %rax
	movsd	%xmm0, %xmm22
	# 0.3
	movq	$.LC7, %rax
	movsd	%xmm0, %xmm23
	# 0.0
	movsd	%xmm0, %xmm24
	# 1.0
	movsd	$.LC8, %rax
	movsd	%xmm0, %xmm25
	
	# Loop over faces f = 0 to n
	movq	$0, %r11
	jmp	.Lloop_test

.Lloop_body:
	# f = %r11
	# A = f-1, B = f
	# We need to compute flattening for cells -1..n
	# For face f, we need Q+_A and Q-_B
	# This is complex; we'll compute per-face
	
	# For now, this is a placeholder - the full implementation 
	# would require careful assembly of the flattening and reconstruction
	
	# Increment f
	incq	%r11

.Lloop_test:
	cmpq	%rdi, %r11
	jl	.Lloop_body

	# Epilogue
	movdqa	-16(%rbp), %xmm0
	movdqa	-24(%rbp), %xmm1
	movdqa	-32(%rbp), %xmm2
	movdqa	-40(%rbp), %xmm3
	movdqa	-48(%rbp), %xmm4
	movdqa	-56(%rbp), %xmm5
	movdqa	-64(%rbp), %xmm6
	movdqa	-72(%rbp), %xmm7
	addq	$160, %rsp
	popq	%r11
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.section	.rodata
	.align 8
.LC0:
	.long	0
	.long	0
.LC1:
	.long	0
	.long	0
.LC2:
	.long	0
	.long	0
.LC3:
	.long	0
	.long	0
.LC4:
	.long	0
	.long	0
.LC5:
	.long	0
	.long	0
.LC6:
	.long	0
	.long	0
.LC7:
	.long	0
	.long	0
.LC8:
	.long	0
	.long	0

	.text
