# mm2.S -- D = alpha*A*B*C + beta*D
# GNU assembler (AT&T syntax), x86-64 Linux, System V ABI.
# Uses AVX/AVX2 only (no AVX-512, no FMA needed).

	.text
	.globl mm2
	.type  mm2, @function
#
# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C,
#          double *D)
#
# Sys V: rdi=ni rsi=nj rdx=nk rcx=nl xmm0=alpha xmm1=beta r8=tmp r9=A
#        stack args: B at 16(%rbp), C at 24(%rbp), D at 32(%rbp)
#
mm2:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$88, %rsp

	# ---------------- spill arguments ----------------
	mov	%r9, 72(%rsp)			# A
	mov	%r8, 80(%rsp)			# tmp
	vmovsd	%xmm0, 0(%rsp)			# alpha
	vmovsd	%xmm1, 8(%rsp)			# beta
	mov	16(%rbp), %rax
	mov	%rax, 16(%rsp)			# B
	mov	24(%rbp), %rax
	mov	%rax, 24(%rsp)			# C
	mov	32(%rbp), %rax
	mov	%rax, 32(%rsp)			# D
	mov	%rdi, 40(%rsp)			# ni
	mov	%rsi, 48(%rsp)			# nj
	mov	%rdx, 56(%rsp)			# nk
	mov	%rcx, 64(%rsp)			# nl

	vbroadcastsd	0(%rsp), %ymm15		# ymm15 = alpha (all lanes)

# ------------------------------------------------------------------
# Phase 1:  tmp = alpha * A * B
#   r15 = i counter, rbx = 8*nj (row stride in bytes for tmp and B)
#   r14 = &tmp[i][0], r13 = &A[i][k] (advances 8 per k => next row start
#   after the k loop, since A has nk columns).  Per k: rax = &B[k][0].
# ------------------------------------------------------------------
	mov	40(%rsp), %r15			# i = ni
	mov	48(%rsp), %rbx
	shl	$3, %rbx			# rbx = 8*nj
	mov	80(%rsp), %r14			# Trow = tmp
	mov	72(%rsp), %r13			# Aptr = A
.Lp1_i:
	# zero the whole tmp row (nj doubles) at r14
	vpxor	%xmm2, %xmm2, %xmm2
	mov	%r14, %rax
	mov	48(%rsp), %rcx
.Lz1:
	cmp	$4, %rcx
	jl	.Lz1t
	vmovups	%ymm2, (%rax)
	add	$32, %rax
	sub	$4, %rcx
	jmp	.Lz1
.Lz1t:
	test	%rcx, %rcx
	jz	.Lz1d
	vmovsd	%xmm2, (%rax)
	add	$8, %rax
	dec	%rcx
	jmp	.Lz1t
.Lz1d:
	mov	16(%rsp), %rax			# Brow = B (row 0)
	mov	56(%rsp), %r12			# k = nk
.Lk1:
	vbroadcastsd	(%r13), %ymm0		# a = A[i][k]
	vmulpd	%ymm15, %ymm0, %ymm0		# every lane = alpha*A[i][k]
	mov	%r14, %rdx			# tmp row walk pointer
	mov	48(%rsp), %rcx			# j = nj
	mov	%rax, %r8			# B row walk pointer
.Lj1:
	cmp	$4, %rcx
	jl	.Lj1t
	vmovups	(%r8), %ymm1			# B[k][j..j+3]
	vmulpd	%ymm0, %ymm1, %ymm1		# a * B[k][j..j+3]
	vaddpd	(%rdx), %ymm1, %ymm1		# += tmp[i][j..j+3]
	vmovups	%ymm1, (%rdx)
	add	$32, %rdx
	add	$32, %r8
	sub	$4, %rcx
	jmp	.Lj1
.Lj1t:
	test	%rcx, %rcx
	jz	.Lj1d
	vmovsd	(%r8), %xmm1			# B[k][j]
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%rdx), %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx)
	add	$8, %rdx
	add	$8, %r8
	dec	%rcx
	jmp	.Lj1t
.Lj1d:
	add	%rbx, %rax			# next B row
	add	$8, %r13			# next A element
	dec	%r12
	jnz	.Lk1
	add	%rbx, %r14			# next tmp row
	dec	%r15
	jnz	.Lp1_i

# ------------------------------------------------------------------
# Phase 2:  D = beta*D + tmp*C     (tmp already contains alpha*A*B)
#   r13 = i counter, rbx = &tmp[i][0], r15 = &D[i][0]
#   r12 = 8*nl (row stride in bytes for C and D), r14 = 8*nj
#   For each j: broadcast t = tmp[i][j], then Drow[l] += t*C[j][l].
# ------------------------------------------------------------------
	mov	40(%rsp), %r13			# i = ni
	mov	80(%rsp), %rbx			# Trow = tmp
	mov	32(%rsp), %r15			# Drow = D
	mov	64(%rsp), %r12
	shl	$3, %r12			# r12 = 8*nl
	mov	48(%rsp), %r14
	shl	$3, %r14			# r14 = 8*nj
.Lp2_i:
	# Drow *= beta
	mov	%r15, %rax
	vbroadcastsd	8(%rsp), %ymm0
	mov	64(%rsp), %rcx
.Ls2:
	cmp	$4, %rcx
	jl	.Ls2t
	vmovups	(%rax), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovups	%ymm1, (%rax)
	add	$32, %rax
	sub	$4, %rcx
	jmp	.Ls2
.Ls2t:
	test	%rcx, %rcx
	jz	.Ls2d
	vmovsd	(%rax), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rax)
	add	$8, %rax
	dec	%rcx
	jmp	.Ls2t
.Ls2d:
	mov	24(%rsp), %r9			# Crow = C (row 0)
	mov	%rbx, %rax			# tmp row walk pointer
	mov	48(%rsp), %rcx			# j = nj
.Lj2:
	vbroadcastsd	(%rax), %ymm4		# t = alpha*tmp[i][j]
	mov	%r15, %rdx			# D row walk pointer
	mov	%r9, %r8			# C row walk pointer
	mov	64(%rsp), %r11			# l = nl
.Ll2:
	cmp	$4, %r11
	jl	.Ll2t
	vmovups	(%r8), %ymm1			# C[j][l..l+3]
	vmulpd	%ymm4, %ymm1, %ymm1		# t * C[j][l..l+3]
	vaddpd	(%rdx), %ymm1, %ymm1		# += D[i][l..l+3]
	vmovups	%ymm1, (%rdx)
	add	$32, %rdx
	add	$32, %r8
	sub	$4, %r11
	jmp	.Ll2
.Ll2t:
	test	%r11, %r11
	jz	.Ll2d
	vmovsd	(%r8), %xmm1			# C[j][l]
	vmulsd	%xmm4, %xmm1, %xmm1
	vaddsd	(%rdx), %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx)
	add	$8, %rdx
	add	$8, %r8
	dec	%r11
	jmp	.Ll2t
.Ll2d:
	add	$8, %rax			# next tmp row entry
	add	%r12, %r9			# next C row
	dec	%rcx
	jnz	.Lj2
	add	%r12, %r15			# next D row
	add	%r14, %rbx			# next tmp row
	dec	%r13
	jnz	.Lp2_i

	add	$88, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.size	mm2, . - mm2
	.section .note.GNU-stack,"",@progbits
