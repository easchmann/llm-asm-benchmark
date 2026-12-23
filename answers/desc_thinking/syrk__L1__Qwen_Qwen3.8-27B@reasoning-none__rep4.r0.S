	.text
	.globl syrk
	.type syrk, @function
syrk:
	# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, r8 = C, r9 = A

	# Move alpha and beta to safe xmm registers
	movsd	%xmm0, %xmm2		# alpha in xmm2
	movsd	%xmm1, %xmm3		# beta in xmm3

	# Save arguments
	mov		%rdi, %r10		# n
	mov		%rsi, %r11		# m
	mov		%r8,  %r12		# C
	mov		%r9,  %r13		# A

	# i = 0
	mov		$0, %r14		# i
.Lrow_loop:
	cmp		%r10, %r14
	jge		.Ldone

	# Compute &A[i][0]
	mov		%r14, %rax
	imul		%r11, %rax		# rax = i * m
	shl		$3, %rax		# rax = i * m * 8
	mov		%r13, %rbx
	add		%rbx, %rax		# rax = &A[i][0]
	mov		%rax, %r15		# save &A[i][0] in r15

	# Compute &C[i][0]
	mov		%r14, %rcx
	imul		%r10, %rcx		# rcx = i * n
	shl		$3, %rcx		# rcx = i * n * 8
	mov		%r12, %rbx
	add		%rbx, %rcx		# rcx = &C[i][0]
	mov		%rcx, %r16		# save &C[i][0] in r16

	# j = 0
	mov		$0, %r17		# j
.Lcol_loop:
	cmp		%r14, %r17
	jg		.Lnext_row

	# Compute &A[j][0]
	mov		%r17, %rax
	imul		%r11, %rax		# rax = j * m
	shl		$3, %rax		# rax = j * m * 8
	mov		%r13, %rbx
	add		%rbx, %rax		# rax = &A[j][0]

	# Compute dot product of A[i] (at r15) and A[j] (at rax)
	# dot = 0
	xorpd	%xmm4, %xmm4		# dot accumulator

	# k = 0
	mov		$0, %r8		# k (using r8 as it's not needed for C anymore since we saved C row ptr)
.Ldot_loop:
	cmp		%r11, %r8
	jge		.Ldot_done

	# Load A[i][k] and A[j][k]
	movsd	(%r15, %r8, 8), %xmm5	# A[i][k]
	mulsd	(%rax, %r8, 8), %xmm5	# A[i][k] * A[j][k]
	addsd	%xmm5, %xmm4			# dot += A[i][k] * A[j][k]

	add		$1, %r8
	jmp		.Ldot_loop

.Ldot_done:
	# dot is in xmm4
	# C[i][j] = beta * C[i][j] + alpha * dot
	# C[i][j] is at &C[i][0] + j * 8 = r16 + r17 * 8

	# Load C[i][j]
	movsd	(%r16, %r17, 8), %xmm5	# C[i][j]
	mulsd	%xmm3, %xmm5			# beta * C[i][j]

	# alpha * dot
	mulsd	%xmm2, %xmm4			# alpha * dot

	# Add them
	addsd	%xmm4, %xmm5			# beta * C[i][j] + alpha * dot

	# Store back
	movsd	%xmm5, (%r16, %r17, 8)

	# j++
	add		$1, %r17
	jmp		.Lcol_loop

.Lnext_row:
	add		$1, %r14
	jmp		.Lrow_loop

.Ldone:
	ret

	.size syrk, .-syrk
