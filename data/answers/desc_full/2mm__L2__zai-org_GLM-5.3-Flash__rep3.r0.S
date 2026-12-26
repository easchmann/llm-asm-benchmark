# mm2.S — D = alpha*A*B*C + beta*D
# GNU assembler, AT&T syntax, System V x86-64 Linux.
# Uses AVX/AVX2 (no FMA, no AVX-512).

	.text
	.globl mm2
	.type  mm2, @function
mm2:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$56, %rsp			# local slots (rsp stays 16-byte aligned)

	# Save arguments (7th..9th args are on the stack: B, C, D)
	mov	%r9, (%rsp)			# A   base
	mov	16(%rbp), %rax
	mov	%rax, 8(%rsp)			# B   base
	mov	24(%rbp), %rax
	mov	%rax, 16(%rsp)			# C   base
	mov	32(%rbp), %rax
	mov	%rax, 24(%rsp)			# D   base
	vmovsd	%xmm0, 32(%rsp)			# alpha
	vmovsd	%xmm1, 40(%rsp)			# beta
	mov	%r8, 48(%rsp)			# tmp base

	mov	%rdi, %rbx			# rbx = ni
	mov	%rsi, %r12			# r12 = nj
	mov	%rdx, %r13			# r13 = nk
	mov	%rcx, %r14			# r14 = nl

# -----------------------------------------------------------------
# Phase 1: tmp = A * B   (tmp is ni x nj)
# r15 walks tmp rows, rsi walks A elements, rax walks B rows.
# -----------------------------------------------------------------
	mov	%r8, %r15			# TPtr = tmp
	mov	%r9, %rsi			# APtr = A
.Lp1_i:
	# zero the current tmp row (nj doubles) at r15
	mov	%r15, %rax
	mov	%r12, %rcx
	vpxor	%xmm2, %xmm2, %xmm2
.Lz_loop:
	cmp	$4, %rcx
	jl	.Lz_tail
	vmovups	%ymm2, (%rax)
	add	$32, %rax
	sub	$4, %rcx
	jmp	.Lz_loop
.Lz_tail:
	test	%rcx, %rcx
	jz	.Lz_done
	vmovsd	%xmm2, (%rax)
	add	$8, %rax
	dec	%rcx
	jmp	.Lz_tail
.Lz_done:
	mov	8(%rsp), %rax			# BPtr = B (row 0)
	mov	%r12, %r9
	shl	$3, %r9				# r9 = 8*nj (B row stride in bytes)
	mov	%r13, %r11			# k = nk
.Lk_loop:
	vbroadcastsd	(%rsi), %ymm0		# a = A[i][k]
	mov	%r15, %rdx			# TPtr (current tmp row)
	mov	%r12, %rcx			# j = nj
	mov	%rax, %r8			# Brow = current B row
.Lj_loop:
	cmp	$4, %rcx
	jl	.Lj_tail
	vmovups	(%r8), %ymm1			# B[k][j..j+3]
	vmulpd	%ymm0, %ymm1, %ymm1		# a * B[k][j..j+3]
	vmovups	(%rdx), %ymm2			# tmp[i][j..j+3]
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovups	%ymm2, (%rdx)
	sub	$4, %rcx
	add	$32, %rdx
	add	$32, %r8
	jmp	.Lj_loop
.Lj_tail:
	test	%rcx, %rcx
	jz	.Lj_done
	vmovsd	(%r8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%rdx), %xmm3
	vaddsd	%xmm1, %xmm3, %xmm3
	vmovsd	%xmm3, (%rdx)
	add	$8, %rdx
	add	$8, %r8
	dec	%rcx
	jmp	.Lj_tail
.Lj_done:
	add	%r9, %rax			# advance to next B row
	add	$8, %rsi			# next A element A[i][k+1]
	dec	%r11
	jnz	.Lk_loop
	add	%r9, %r15			# advance to next tmp row
	dec	%rbx
	jnz	.Lp1_i

# -----------------------------------------------------------------
# Phase 2: D = beta*D + alpha * tmp * C
# For each i: tmp row *= alpha, D row *= beta, then
# for each j: D_row += tmp[i][j] * C_row(j)  (outer-product update,
# vectorized over l).
# -----------------------------------------------------------------
	mov	%rdi, %rbx			# rbx = ni (rdi was never clobbered)
	mov	48(%rsp), %r15			# TPtr = tmp
	mov	24(%rsp), %rsi			# DPtr = D
.Lp2_i:
	# tmp row *= alpha
	vbroadcastsd	32(%rsp), %ymm0
	mov	%r15, %rax
	mov	%r12, %rcx
.Lsa_loop:
	cmp	$4, %rcx
	jl	.Lsa_tail
	vmovups	(%rax), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovups	%ymm1, (%rax)
	add	$32, %rax
	sub	$4, %rcx
	jmp	.Lsa_loop
.Lsa_tail:
	test	%rcx, %rcx
	jz	.Lsa_done
	vmovsd	(%rax), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rax)
	add	$8, %rax
	dec	%rcx
	jmp	.Lsa_tail
.Lsa_done:
	# D row *= beta
	vbroadcastsd	40(%rsp), %ymm0
	mov	%rsi, %rax
	mov	%r14, %rcx
.Lsb_loop:
	cmp	$4, %rcx
	jl	.Lsb_tail
	vmovups	(%rax), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovups	%ymm1, (%rax)
	add	$32, %rax
	sub	$4, %rcx
	jmp	.Lsb_loop
.Lsb_tail:
	test	%rcx, %rcx
	jz	.Lsb_done
	vmovsd	(%rax), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rax)
	add	$8, %rax
	dec	%rcx
	jmp	.Lsb_tail
.Lsb_done:
	mov	%r14, %r9
	shl	$3, %r9				# r9 = 8*nl (C row stride in bytes)
	mov	%r15, %rax			# walks Trow entries
	mov	16(%rsp), %r8			# Crow = C (row 0)
	mov	%r12, %r11			# j = nj
.Lj2_loop:
	vbroadcastsd	(%rax), %ymm4		# c = alpha*tmp[i][j] (in all lanes)
	mov	%rsi, %rdx			# Drow
	mov	%r14, %rcx			# l = nl
.Ll_loop:
	cmp	$4, %rcx
	jl	.Ll_tail
	vmovups	(%r8), %ymm1			# C[j][l..l+3]
	vmulpd	%ymm4, %ymm1, %ymm1		# c * C[j][l..l+3]
	vmovups	(%rdx), %ymm2			# D[i][l..l+3]
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovups	%ymm2, (%rdx)
	sub	$4, %rcx
	add	$32, %rdx
	add	$32, %r8
	jmp	.Ll_loop
.Ll_tail:
	test	%rcx, %rcx
	jz	.Ll_done
	vmovsd	(%r8), %xmm1
	vmulsd	%xmm4, %xmm1, %xmm1
	vmovsd	(%rdx), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx)
	add	$8, %rdx
	add	$8, %r8
	dec	%rcx
	jmp	.Ll_tail
.Ll_done:
	add	$8, %rax			# next Trow entry
	add	%r9, %r8			# next C row
	dec	%r11
	jnz	.Lj2_loop
	mov	%r12, %r10
	shl	$3, %r10
	add	%r10, %r15			# next tmp row (+= 8*nj)
	add	%r9, %rsi			# next D row (+= 8*nl)
	dec	%rbx
	jnz	.Lp2_i

	add	$56, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.size	mm2, . - mm2
	.section .note.GNU-stack,"",@progbits
