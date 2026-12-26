# Cholesky factorisation, row-oriented (Cholesky-Crout), lower triangle, row-major.
# long cholesky(long n, double *A)   rdi = n, rsi = A
# Uses only caller-saved registers, so no stack frame is needed.

	.text
	.globl cholesky
	.type cholesky, @function
cholesky:
	mov	%rdi, %r9
	shl	$3, %r9			# r9  = row stride in bytes (n*8)
	xor	%r8d, %r8d		# r8  = i (current row)
	mov	%rsi, %r10		# r10 = pointer to row i

.Lrow:
	cmp	%rdi, %r8
	jge	.Lsuccess
	xor	%ecx, %ecx		# rcx = j
	mov	%rsi, %r11		# r11 = pointer to row j (j = 0)

.Lcol:
	cmp	%r8, %rcx		# off-diagonal while j < i
	jge	.Ldiag

	# acc = sum_{k<j} A[i][k] * A[j][k]
	xorpd	%xmm0, %xmm0
	xor	%edx, %edx		# rdx = k
.Ldot1:
	cmp	%rcx, %rdx
	jge	.Ldot1done
	movsd	(%r10,%rdx,8), %xmm1
	mulsd	(%r11,%rdx,8), %xmm1
	addsd	%xmm1, %xmm0
	inc	%rdx
	jmp	.Ldot1
.Ldot1done:
	# A[i][j] = (A[i][j] - acc) / A[j][j]
	movsd	(%r10,%rcx,8), %xmm1
	subsd	%xmm0, %xmm1
	divsd	(%r11,%rcx,8), %xmm1
	movsd	%xmm1, (%r10,%rcx,8)

	inc	%rcx
	mov	%rcx, %rax
	imul	%r9, %rax
	lea	(%rsi,%rax), %r11	# r11 = pointer to row j (new j)
	jmp	.Lcol

.Ldiag:				# rcx == i here
	# s = A[i][i] - sum_{k<i} A[i][k]^2
	xorpd	%xmm1, %xmm1
	xor	%edx, %edx
.Ldot2:
	cmp	%rcx, %rdx
	jge	.Ldot2done
	movsd	(%r10,%rdx,8), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	inc	%rdx
	jmp	.Ldot2
.Ldot2done:
	movsd	(%r10,%rcx,8), %xmm0
	subsd	%xmm1, %xmm0
	xorpd	%xmm2, %xmm2
	ucomisd	%xmm2, %xmm0		# flags from xmm0 - 0; "ja" is false for NaN
	ja	.Ldiag_ok
	lea	1(%r8), %rax		# not positive definite: return i + 1
	ret

.Ldiag_ok:
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, (%r10,%rcx,8)
	inc	%r8
	add	%r9, %r10		# advance to next row
	jmp	.Lrow

.Lsuccess:
	xor	%eax, %eax
	ret

	.size cholesky, .-cholesky

	.section .note.GNU-stack,"",@progbits
