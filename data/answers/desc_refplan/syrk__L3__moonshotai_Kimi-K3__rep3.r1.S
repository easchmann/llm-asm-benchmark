	.text
	.globl	syrk
	.type	syrk, @function
# void syrk(long n, long m, double alpha, double beta,
#           double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
syrk:
	push	%rbx
	mov	%rsi, %rbx
	and	$-4, %rbx		# rbx = m & -4 (vector loop bound)

	mov	%rcx, %r8		# r8 = pointer to row i of A (start at A)
	mov	%rdx, %r9		# r9 = pointer to current row of C
	xor	%edx, %edx		# rdx = i = 0

.Louter:
	cmp	%rdi, %rdx		# i < n ?
	jge	.Ldone

	mov	%rcx, %r10		# r10 = pointer to row j of A (start at A)
	xor	%r11d, %r11d		# r11 = j = 0

.Linner:
	cmp	%rdx, %r11		# j <= i ? (lower triangle incl. diagonal)
	jg	.Linner_done

	# dot product d = sum_k A[i][k] * A[j][k]
	vxorpd	%ymm2, %ymm2, %ymm2	# accumulator = 0
	xor	%eax, %eax		# rax = k = 0

.Lvec:
	cmp	%rbx, %rax		# k < m & -4 ?
	jge	.Lvec_done
	vmovupd	(%r8,%rax,8), %ymm3
	vmulpd	(%r10,%rax,8), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	add	$4, %rax
	jmp	.Lvec
.Lvec_done:

	# horizontal sum of ymm2 into low element of xmm2
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2

.Lscalar:
	cmp	%rsi, %rax		# k < m ?
	jge	.Lscalar_done
	vmovsd	(%r8,%rax,8), %xmm3
	vmulsd	(%r10,%rax,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	inc	%rax
	jmp	.Lscalar
.Lscalar_done:

	# C[i][j] = beta * C[i][j] + alpha * d
	vmovsd	(%r9,%r11,8), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3	# beta * C[i][j]
	vmulsd	%xmm0, %xmm2, %xmm2	# alpha * d
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r9,%r11,8)

	lea	(%r10,%rsi,8), %r10	# row j of A += m
	inc	%r11			# j++
	jmp	.Linner

.Linner_done:
	lea	(%r9,%rdi,8), %r9	# C row += n
	lea	(%r8,%rsi,8), %r8	# row i of A += m
	inc	%rdx			# i++
	jmp	.Louter

.Ldone:
	pop	%rbx
	vzeroupper
	ret
	.size	syrk, .-syrk
	.section	.note.GNU-stack,"",@progbits
