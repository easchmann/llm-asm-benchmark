.text
.globl heat3d

.Lc0125:
	.quad 0x3FC0000000000000
.Lsix:
	.quad 0x4018000000000000

heat3d:
	# System V x86-64 calling convention
	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	# Callee-saved: rbx, rbp, r12-r15, and stack

	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	push	%r11

	sub	$64, %rsp
	and	$-16, %rsp		# Ensure 16-byte alignment for SSE

	mov	%rdi, %r12		# r12 = tsteps
	mov	%rsi, %r13		# r13 = n
	mov	%rdx, %r14		# r14 = A
	mov	%rcx, %r15		# r15 = B

	# Compute constants on stack
	# -8(%rbp)  = n2
	# -16(%rbp) = 8n  (byte offset for one row)
	# -24(%rbp) = 8n2 (byte offset for one i-slice)
	# -32(%rbp) = n-2  (max index for interior, i.e., loop goes 1 to n-2 inclusive)

	mov	%r13, %rax
	imul	%r13, %rax		# rax = n^2
	mov	%rax, -8(%rbp)	# n2

	mov	%r13, %rax
	imul	$8, %rax		# rax = 8n
	mov	%rax, -16(%rbp)	# 8n bytes

	mov	-8(%rbp), %rax
	imul	$8, %rax		# rax = 8n^2
	mov	%rax, -24(%rbp)	# 8n2 bytes

	mov	%r13, %rax
	sub	$2, %rax		# rax = n-2
	mov	%rax, -32(%rbp)	# n-2

.Louter:
	cmp	$0, %r12
	jle	.Ldone

	# Loop over i from 1 to n-2
	mov	$1, %r8
.Li:
	# Compute base offset for i: i * n2 * 8 bytes
	mov	%r8, %rax
	mov	-8(%rbp), %rcx
	imul	%rcx, %rax		# rax = i * n2
	imul	$8, %rax		# rax = i * n2 * 8 (bytes)

	# Loop over j from 1 to n-2
	mov	$1, %r9
.Lj:
	# Add j * n * 8 bytes
	mov	%r9, %rcx
	mov	%r13, %rdx
	imul	%rdx, %rcx		# rcx = j * n
	imul	$8, %rcx		# rcx = j * n * 8
	add	%rax, %rcx		# rcx = (i*n2 + j*n) * 8

	# Loop over k from 1 to n-2
	mov	$1, %r10
.Lk:
	# Current offset: rcx + k*8
	mov	%r10, %rax
	imul	$8, %rax		# rax = k*8
	add	%rcx, %rax		# rax = (i*n2 + j*n + k) * 8

	# rax is the byte offset for element (i,j,k)

	# Load the 7 needed values:
	# A[i,j,k], A[i+1,j,k], A[i-1,j,k], A[i,j+1,k], A[i,j-1,k], A[i,j,k+1], A[i,j,k-1]

	# Center: A[i,j,k]
	mov	%r14, %rbx
	movsd	(%rbx, %rax, 1), %xmm0

	# i-1: offset - n2*8
	mov	-24(%rbp), %r11	# 8n2
	sub	%r11, %rax
	movsd	(%rbx, %rax, 1), %xmm1
	add	%r11, %rax		# restore

	# i+1: offset + n2*8
	add	%r11, %rax
	movsd	(%rbx, %rax, 1), %xmm2
	sub	%r11, %rax		# restore

	# j-1: offset - n*8
	mov	-16(%rbp), %r11	# 8n
	sub	%r11, %rax
	movsd	(%rbx, %rax, 1), %xmm3
	add	%r11, %rax		# restore

	# j+1: offset + n*8
	add	%r11, %rax
	movsd	(%rbx, %rax, 1), %xmm4
	sub	%r11, %rax		# restore

	# k-1: offset - 8
	sub	$8, %rax
	movsd	(%rbx, %rax, 1), %xmm5
	add	$8, %rax		# restore

	# k+1: offset + 8
	add	$8, %rax
	movsd	(%rbx, %rax, 1), %xmm6
	sub	$8, %rax		# restore

	# Compute: D_i = (i+1) - 2*center + (i-1)
	# = xmm2 + xmm1 - 2*xmm0
	addsd	%xmm1, %xmm2		# xmm2 = (i+1) + (i-1)
	movsd	%xmm0, %xmm7
	addsd	%xmm0, %xmm7		# xmm7 = 2*center
	subsd	%xmm7, %xmm2		# xmm2 = D_i

	# D_j = (j+1) - 2*center + (j-1) = xmm4 + xmm3 - 2*center
	addsd	%xmm3, %xmm4		# xmm4 = (j+1) + (j-1)
	movsd	%xmm0, %xmm7
	addsd	%xmm0, %xmm7		# xmm7 = 2*center
	subsd	%xmm7, %xmm4		# xmm4 = D_j

	# D_k = (k+1) - 2*center + (k-1) = xmm6 + xmm5 - 2*center
	addsd	%xmm5, %xmm6		# xmm6 = (k+1) + (k-1)
	movsd	%xmm0, %xmm7
	addsd	%xmm0, %xmm7		# xmm7 = 2*center
	subsd	%xmm7, %xmm6		# xmm6 = D_k

	# Sum = D_i + D_j + D_k
	addsd	%xmm4, %xmm2		# xmm2 = D_i + D_j
	addsd	%xmm6, %xmm2		# xmm2 = D_i + D_j + D_k

	# result = center + 0.125 * Sum
	movsd	.Lc0125(%rip), %xmm7
	mulsd	%xmm2, %xmm7		# xmm7 = 0.125 * Sum
	addsd	%xmm0, %xmm7		# xmm7 = center + 0.125*Sum

	# Store to dst
	mov	%r15, %rbx
	movsd	%xmm7, (%rbx, %rax, 1)

	# Next k
	inc	%r10
	mov	-32(%rbp), %rax
	cmp	%rax, %r10
	jg	.Lk_done
	jmp	.Lk
.Lk_done:
	# Next j
	inc	%r9
	mov	-32(%rbp), %rax
	cmp	%rax, %r9
	jg	.Lj_done
	jmp	.Lj
.Lj_done:
	# Next i
	inc	%r8
	mov	-32(%rbp), %rax
	cmp	%rax, %r8
	jg	.Li_done
	jmp	.Li
.Li_done:

	# After one full pass, swap A and B
	xchg	%r14, %r15
	dec	%r12
	jmp	.Louter

.Ldone:
	add	$64, %rsp
	and	$-16, %rsp
	pop	%r11
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
