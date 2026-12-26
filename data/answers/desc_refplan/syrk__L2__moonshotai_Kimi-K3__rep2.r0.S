	.text
	.globl	syrk
	.type	syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#   rdi = n, rsi = m, rdx = C, rcx = A, xmm0 = alpha, xmm1 = beta
#
# Register use:
#   rbx = m & -4 (vector loop bound, callee-saved)
#   rdx = i (row index), reused after C is copied to r9
#   r9  = pointer to row i of C
#   r8  = pointer to row i of A
#   r10 = pointer to row j of A
#   r11 = j (column index), rax = k
#   xmm0/xmm1 keep alpha/beta, ymm2 = accumulator, ymm3/xmm4 = temps

syrk:
	push	%rbx
	mov	%rsi, %rbx
	and	$-4, %rbx		# rbx = m rounded down to a multiple of 4

	mov	%rdx, %r9		# r9 = row i of C
	xor	%edx, %edx		# i = 0
	mov	%rcx, %r8		# r8 = row i of A

.Lrow:
	cmp	%rdi, %rdx
	jae	.Ldone			# done when i >= n

	mov	%rcx, %r10		# row j of A starts at row 0
	xor	%r11d, %r11d		# j = 0

.Lcol:
	cmp	%rdx, %r11
	ja	.Lrowdone		# only j <= i (lower triangle)

	# d = dot product of A[i][*] and A[j][*] over m elements
	vxorpd	%ymm2, %ymm2, %ymm2	# accumulator = 0
	xor	%eax, %eax		# k = 0

.Lvec:
	cmp	%rbx, %rax
	jae	.Lvecend		# vector part: k < m & -4, step 4
	vmovupd	(%r8,%rax,8), %ymm3
	vmulpd	(%r10,%rax,8), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	add	$4, %rax
	jmp	.Lvec
.Lvecend:

	# reduce 4 lanes of ymm2 to a scalar in xmm2
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2	# lane01 + lane23
	vunpckhpd	%xmm2, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2	# all lanes in xmm2[0]

.Ltail:
	cmp	%rsi, %rax
	jae	.Ltailend		# scalar tail: k < m
	vmovsd	(%r8,%rax,8), %xmm3
	vmulsd	(%r10,%rax,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	inc	%rax
	jmp	.Ltail
.Ltailend:

	# C[i][j] = beta * C[i][j] + alpha * d
	vmovsd	(%r9,%r11,8), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3	# beta * C[i][j]
	vmulsd	%xmm2, %xmm0, %xmm4	# alpha * d
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	%xmm3, (%r9,%r11,8)

	lea	(%r10,%rsi,8), %r10	# row j+1 of A
	inc	%r11
	jmp	.Lcol
.Lrowdone:

	lea	(%r9,%rdi,8), %r9	# row i+1 of C
	lea	(%r8,%rsi,8), %r8	# row i+1 of A
	inc	%rdx
	jmp	.Lrow

.Ldone:
	pop	%rbx
	vzeroupper
	ret
	.size	syrk, .-syrk

	.section	.note.GNU-stack,"",@progbits
