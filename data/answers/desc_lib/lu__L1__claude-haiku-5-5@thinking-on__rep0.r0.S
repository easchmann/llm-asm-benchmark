	.text
	.globl	lu
	.type	lu, @function

# long lu(long n, double *A, long *ipiv)
#   rdi = n, rsi = A, rdx = ipiv
#
# Register use:
#   r12 = n
#   r13 = A
#   r14 = ipiv
#   r15 = k
#   rbx = info
#   rbp = p (pivot row)
#   r9  = row stride in bytes (n*8)
#   rcx = &A[k][k]
#   xmm15 = 0x7fffffffffffffff in each lane (abs mask)

lu:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %r12
	mov	%rsi, %r13
	mov	%rdx, %r14
	xor	%ebx, %ebx		# info = 0
	xor	%r15d, %r15d		# k = 0

	pcmpeqd	%xmm15, %xmm15
	psrlq	$1, %xmm15		# abs mask

	mov	%r12, %r9
	shl	$3, %r9			# r9 = n*8

.Lk:
	cmp	%r12, %r15
	jge	.Ldone

	# rax = &A[k][0]
	mov	%r15, %rax
	imul	%r9, %rax
	lea	(%r13, %rax), %rax
	# rcx = &A[k][k]
	lea	(%rax, %r15, 8), %rcx

	# ---- pivot search: smallest i>=k with max |A[i][k]| ----
	movsd	(%rcx), %xmm0
	andpd	%xmm15, %xmm0		# max = |A[k][k]|
	mov	%r15, %rbp		# p = k
	lea	1(%r15), %rax		# i = k+1
	lea	(%rcx, %r9), %rsi	# &A[i][k]
.Lsearch:
	cmp	%r12, %rax
	jge	.Lsdone
	movsd	(%rsi), %xmm1
	andpd	%xmm15, %xmm1
	ucomisd	%xmm0, %xmm1		# xmm1 > xmm0 ?
	jbe	.Lsnext
	movsd	%xmm1, %xmm0
	mov	%rax, %rbp
.Lsnext:
	inc	%rax
	add	%r9, %rsi
	jmp	.Lsearch
.Lsdone:
	mov	%rbp, (%r14, %r15, 8)	# ipiv[k] = p

	# ---- check A[p][k] != 0 ----
	mov	%rbp, %rdx
	imul	%r9, %rdx
	lea	(%r13, %rdx), %rdx
	lea	(%rdx, %r15, 8), %rdx	# &A[p][k]
	movsd	(%rdx), %xmm1
	xorpd	%xmm2, %xmm2
	ucomisd	%xmm2, %xmm1
	jp	.Lnz			# unordered (NaN) -> nonzero
	jne	.Lnz

	# zero pivot column
	test	%rbx, %rbx
	jnz	.Lupd
	lea	1(%r15), %rbx		# info = k+1
	jmp	.Lupd

.Lnz:
	# swap rows k and p if different
	cmp	%rbp, %r15
	je	.Lnoswap
	mov	%r15, %rax
	imul	%r9, %rax
	lea	(%r13, %rax), %rsi	# row k
	mov	%rbp, %rax
	imul	%r9, %rax
	lea	(%r13, %rax), %rdi	# row p
	xor	%eax, %eax
.Lswap:
	cmp	%r12, %rax
	jge	.Lnoswap
	movsd	(%rsi, %rax, 8), %xmm3
	movsd	(%rdi, %rax, 8), %xmm4
	movsd	%xmm4, (%rsi, %rax, 8)
	movsd	%xmm3, (%rdi, %rax, 8)
	inc	%rax
	jmp	.Lswap
.Lnoswap:

	# ---- scale column k below the pivot ----
	movsd	(%rcx), %xmm3		# pivot A[k][k]
	mov	%rcx, %rsi
	add	%r9, %rsi		# &A[k+1][k]
	lea	1(%r15), %rax		# i = k+1
.Ldiv:
	cmp	%r12, %rax
	jge	.Lupd
	movsd	(%rsi), %xmm1
	divsd	%xmm3, %xmm1
	movsd	%xmm1, (%rsi)
	inc	%rax
	add	%r9, %rsi
	jmp	.Ldiv

	# ---- trailing submatrix update ----
.Lupd:
	lea	1(%r15), %r10		# i = k+1
	lea	(%rcx, %r9), %r11	# &A[i][k]
.Lui:
	cmp	%r12, %r10
	jge	.Lknext
	movsd	(%r11), %xmm1		# l = A[i][k]
	mov	$1, %eax		# t = j - k, from 1
.Lj:
	lea	(%r15, %rax), %rdx	# j = k + t
	cmp	%r12, %rdx
	jge	.Ljdone
	movsd	(%rcx, %rax, 8), %xmm2	# A[k][j]
	mulsd	%xmm1, %xmm2
	movsd	(%r11, %rax, 8), %xmm3	# A[i][j]
	subsd	%xmm2, %xmm3
	movsd	%xmm3, (%r11, %rax, 8)
	inc	%rax
	jmp	.Lj
.Ljdone:
	inc	%r10
	add	%r9, %r11
	jmp	.Lui

.Lknext:
	inc	%r15
	jmp	.Lk

.Ldone:
	mov	%rbx, %rax

	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret

	.size	lu, .-lu

	.section	.note.GNU-stack,"",@progbits
