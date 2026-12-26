	.text
	.globl	cholesky
	.type	cholesky, @function

# long cholesky(long n, double *A)
# rdi = n, rsi = A
cholesky:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	# Use regs: 
	# rdi = n (preserve), rsi = A (preserve base pointer)
	# r8  = i
	# r9  = j
	# r10 = k
	# r11 = n-1 (for inner loop)
	# rax, rcx, rdx temps
	# xmm0 = d, xmm1 = s, xmm2 = temp0, xmm3 = temp1
	
	mov	%rdi, %r12		# r12 = n
	mov	%rsi, %r13		# r13 = A
	xor	%r9d, %r9d		# j = 0

.Lj_loop:
	cmp	%r12, %r9
	jge	.Ldone

	# d = A[j*n + j]
	mov	%r9, %rax
	imul	%r12, %rax
	add	%r9, %rax
	shl	$3, %rax
	add	%r13, %rax
	movsd	(%rax), %xmm0		# xmm0 = d
	
	# for k=0..j-1 : d -= A[j*n+k] * A[j*n+k]
	test	%r9, %r9
	jle	.Ldiag_done
	xor	%r10d, %r10d		# k = 0
	mov	%r9, %rax
	imul	%r12, %rax		# rax = j*n
	shl	$3, %rax
	add	%r13, %rax		# rax = &A[j*n + 0]
	
.Lk_diag_loop:
	movsd	(%rax,%r10,8), %xmm2
	mulsd	%xmm2, %xmm2
	subsd	%xmm2, %xmm0
	inc	%r10
	cmp	%r9, %r10
	jl	.Lk_diag_loop
	
.Ldiag_done:
	# if (!(d > 0.0)) return j+1
	xorps	%xmm2, %xmm2
	ucomisd	%xmm2, %xmm0
	jbe	.Lfail		# d <= 0

	# d = sqrt(d)
	sqrtsd	%xmm0, %xmm0
	# A[j*n+j] = d
	mov	%r9, %rax
	imul	%r12, %rax
	add	%r9, %rax
	shl	$3, %rax
	add	%r13, %rax
	movsd	%xmm0, (%rax)
	
	# for i=j+1 .. n-1
	lea	1(%r9), %r8		# i = j+1
	cmp	%r12, %r8
	jge	.Lnext_j

.Li_loop:
	# s = A[i*n+j]
	mov	%r8, %rax
	imul	%r12, %rax
	add	%r9, %rax
	shl	$3, %rax
	add	%r13, %rax
	movsd	(%rax), %xmm1		# xmm1 = s
	
	# for k=0..j-1: s -= A[i*n+k] * A[j*n+k]
	test	%r9, %r9
	jle	.Lafter_k
	xor	%r10d, %r10d		# k=0
	# compute base pointers: &A[i*n + 0] and &A[j*n + 0]
	mov	%r8, %rax
	imul	%r12, %rax
	shl	$3, %rax
	add	%r13, %rax		# rax = &A[i*n+0]
	mov	%r9, %rcx
	imul	%r12, %rcx
	shl	$3, %rcx
	add	%r13, %rcx		# rcx = &A[j*n+0]
	
.Lk_inner:
	movsd	(%rax,%r10,8), %xmm2	# A[i*n+k]
	movsd	(%rcx,%r10,8), %xmm3	# A[j*n+k]
	mulsd	%xmm3, %xmm2
	subsd	%xmm2, %xmm1
	inc	%r10
	cmp	%r9, %r10
	jl	.Lk_inner

.Lafter_k:
	# A[i*n+j] = s / d
	divsd	%xmm0, %xmm1
	mov	%r8, %rax
	imul	%r12, %rax
	add	%r9, %rax
	shl	$3, %rax
	add	%r13, %rax
	movsd	%xmm1, (%rax)
	
	inc	%r8
	cmp	%r12, %r8
	jl	.Li_loop

.Lnext_j:
	inc	%r9
	jmp	.Lj_loop

.Lfail:
	mov	%r9, %rax
	inc	%rax		# return j+1
	jmp	.Lret

.Ldone:
	xor	%eax, %eax	# return 0

.Lret:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	cholesky, .-cholesky
