	.text
	.globl syrk
	.type syrk, @function
syrk:
	# System V: rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A
	# Callee-saved: rbx, r12-r15, rbp, rdi(rsi is caller-saved)
	# We'll use: r12=C, r13=A, r14=n, r15=m
	# xmm2=alpha, xmm3=beta

	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov		%rdx, %r12		# r12 = C
	mov		%rcx, %r13		# r13 = A
	mov		%rdi, %r14		# r14 = n
	mov		%rsi, %r15		# r15 = m

	movsd	%xmm0, %xmm2		# alpha
	movsd	%xmm1, %xmm3		# beta

	# i = 0
	mov		$0, %rax

.Lrow_loop:
	cmp		%r14, %rax
	jge		.Ldone

	# rax = i
	# &A[i][0] = A + i * m * 8
	mov		%rax, %rcx
	imul		%r15, %rcx
	leaq	(,%rcx,8), %rcx
	add		%r13, %rcx		# rcx = &A[i][0]

	# &C[i][0] = C + i * n * 8
	mov		%rax, %rdx
	imul		%r14, %rdx
	leaq	(,%rdx,8), %rdx
	add		%r12, %rdx		# rdx = &C[i][0]

	# j = 0 to i
	mov		$0, %rbx		# rbx = j

.Lcol_loop:
	cmp		%rax, %rbx
	jg		.Lnext_row

	# &A[j][0] = A + j * m * 8
	mov		%rbx, %r10
	imul		%r15, %r10
	leaq	(,%r10,8), %r10
	add		%r13, %r10		# r10 = &A[j][0]

	# Dot product: xmm4 = sum_{k=0}^{m-1} A[i][k] * A[j][k]
	xorpd	%xmm4, %xmm4
	mov		$0, %r11		# k

.Ldot_loop:
	cmp		%r15, %r11
	jge		.Ldot_done

	movsd	(%rcx, %r11, 8), %xmm5
	mulsd	(%r10, %r11, 8), %xmm5
	addsd	%xmm5, %xmm4

	add		$1, %r11
	jmp		.Ldot_loop

.Ldot_done:
	# C[i][j] = beta * C[i][j] + alpha * dot
	# C[i][j] at rdx + rbx * 8
	movsd	(%rdx, %rbx, 8), %xmm5
	mulsd	%xmm3, %xmm5		# beta * C[i][j]
	mulsd	%xmm2, %xmm4		# alpha * dot
	addsd	%xmm4, %xmm5
	movsd	%xmm5, (%rdx, %rbx, 8)

	add		$1, %rbx
	jmp		.Lcol_loop

.Lnext_row:
	add		$1, %rax
	jmp		.Lrow_loop

.Ldone:
	pop		%r15
	pop		%r14
	pop		%r13
	pop		%r12
	pop		%rbx
	ret

	.size syrk, .-syrk
