# lu(long n, double *A, long *ipiv) -> long info
# System V AMD64: n=%rdi, A=%rsi, ipiv=%rdx, return in %rax.
# Right-looking LU factorization with partial pivoting (scalar SSE2).
# Callee-saved registers used: rbx, rbp, r12-r15 (saved/restored).

	.text
	.globl	lu
	.type	lu, @function
lu:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %r12		# r12 = n
	mov	%rsi, %r13		# r13 = A base
	mov	%rdx, %r14		# r14 = ipiv
	mov	%r12, %r15
	shl	$3, %r15		# r15 = row stride in bytes (n*8)
	xor	%ebx, %ebx		# rbx = info = 0
	xor	%ebp, %ebp		# rbp = k = 0

	# xmm15 = 0x7FFFFFFFFFFFFFFF in each lane (abs mask)
	pcmpeqd	%xmm15, %xmm15
	psrlq	$1, %xmm15

.Lk_loop:
	cmp	%r12, %rbp
	jge	.Ldone

	# rcx = &A[k][k]
	mov	%rbp, %rax
	imul	%r15, %rax
	lea	(%r13,%rax), %rax
	lea	(%rax,%rbp,8), %rcx

	# pivot search: xmm0 = |A[k][k]|, r8 = p = k
	movsd	(%rcx), %xmm0
	andpd	%xmm15, %xmm0
	mov	%rbp, %r8
	lea	1(%rbp), %rdi		# i = k+1
	lea	(%rcx,%r15), %r9	# &A[k+1][k]

.Lpiv:
	cmp	%r12, %rdi
	jge	.Lpiv_done
	movsd	(%r9), %xmm1
	andpd	%xmm15, %xmm1
	ucomisd	%xmm0, %xmm1		# compare |A[i][k]| with current max
	jbe	.Lpiv_next
	movsd	%xmm1, %xmm0
	mov	%rdi, %r8
.Lpiv_next:
	add	%r15, %r9
	inc	%rdi
	jmp	.Lpiv
.Lpiv_done:
	mov	%r8, (%r14,%rbp,8)	# ipiv[k] = p

	# rax = &A[p][k]; xmm2 = A[p][k]
	mov	%r8, %rax
	imul	%r15, %rax
	lea	(%r13,%rax), %rax
	lea	(%rax,%rbp,8), %rax
	movsd	(%rax), %xmm2
	xorpd	%xmm3, %xmm3
	ucomisd	%xmm3, %xmm2
	jp	.Lnz			# unordered -> nonzero
	je	.Lz			# equal to zero
.Lnz:
	# swap rows k and p if different
	cmp	%r8, %rbp
	je	.Lnoswap
	mov	%rbp, %rax
	imul	%r15, %rax
	lea	(%r13,%rax), %rsi	# row k base
	mov	%r8, %rax
	imul	%r15, %rax
	lea	(%r13,%rax), %rdi	# row p base
	xor	%eax, %eax		# byte offset
.Lswap:
	cmp	%r15, %rax
	jge	.Lnoswap
	movsd	(%rsi,%rax), %xmm0
	movsd	(%rdi,%rax), %xmm1
	movsd	%xmm1, (%rsi,%rax)
	movsd	%xmm0, (%rdi,%rax)
	add	$8, %rax
	jmp	.Lswap
.Lnoswap:
	# rcx = &A[k][k] (pivot), xmm4 = pivot
	mov	%rbp, %rax
	imul	%r15, %rax
	lea	(%r13,%rax), %rax
	lea	(%rax,%rbp,8), %rcx
	movsd	(%rcx), %xmm4

	# scale: A[i][k] /= pivot for i = k+1..n-1
	lea	1(%rbp), %rdi
	add	%r15, %rcx		# &A[k+1][k]
.Lscale:
	cmp	%r12, %rdi
	jge	.Lscale_done
	movsd	(%rcx), %xmm1
	divsd	%xmm4, %xmm1
	movsd	%xmm1, (%rcx)
	add	%r15, %rcx
	inc	%rdi
	jmp	.Lscale
.Lscale_done:
	jmp	.Lupdate

.Lz:
	# singular pivot: record first occurrence
	test	%rbx, %rbx
	jnz	.Lupdate
	lea	1(%rbp), %rbx

.Lupdate:
	# r8 = n-k-1 (inner count)
	mov	%r12, %r8
	sub	%rbp, %r8
	dec	%r8
	# rsi = &A[k][k+1]
	mov	%rbp, %rax
	imul	%r15, %rax
	lea	(%r13,%rax), %rsi
	lea	8(%rsi,%rbp,8), %rsi
	# r9 = row k+1 base, rdi = i = k+1
	mov	%rbp, %rax
	inc	%rax
	imul	%r15, %rax
	lea	(%r13,%rax), %r9
	lea	1(%rbp), %rdi

.Lui:
	cmp	%r12, %rdi
	jge	.Lupdone
	movsd	(%r9,%rbp,8), %xmm5	# A[i][k]
	lea	8(%r9,%rbp,8), %rcx	# &A[i][k+1]
	mov	%rsi, %rdx		# &A[k][k+1]
	mov	%r8, %r10		# j count
.Luj:
	test	%r10, %r10
	jz	.Luj_done
	movsd	(%rdx), %xmm6
	mulsd	%xmm5, %xmm6
	movsd	(%rcx), %xmm7
	subsd	%xmm6, %xmm7
	movsd	%xmm7, (%rcx)
	add	$8, %rcx
	add	$8, %rdx
	dec	%r10
	jmp	.Luj
.Luj_done:
	add	%r15, %r9
	inc	%rdi
	jmp	.Lui

.Lupdone:
	inc	%rbp
	jmp	.Lk_loop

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
