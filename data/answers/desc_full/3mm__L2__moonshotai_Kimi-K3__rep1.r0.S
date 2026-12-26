	.text
	.globl	mm3
	.type	mm3, @function

# -----------------------------------------------------------------------
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
#   rdi=ni  rsi=nj  rdx=nk  rcx=nl  r8=nm  r9=E
#   stack at entry: 8(%rsp)=A 16=B 24=F 32=C 40=D 48=G
#
# Computes E = A*B, then F = C*D, then G = E*F  (row-major doubles).
# -----------------------------------------------------------------------

# Macro: OUT(m x n) = X(m x p) * Y(p x n)
#   Xr,Yr,Or : registers with base pointers of X, Y, OUT
#   MS,PS,NS : frame slots holding m, p, n
# Clobbers rax,rcx,rdx,rsi,rdi,r8,r15, ymm0-2.
# Frame scratch slots: 40(%rsp)=(n&~3)*8, 48(%rsp)=p*8, 56(%rsp)=n*8.
	.macro	MMUL	Xr, Yr, Or, MS, PS, NS
	mov	\PS, %rax
	shl	\$3, %rax
	mov	%rax, 48(%rsp)		# p*8
	mov	\NS, %rax
	shl	\$3, %rax
	mov	%rax, 56(%rsp)		# n*8 (row stride of Y and OUT)
	mov	\NS, %rax
	and	\$-4, %rax
	shl	\$3, %rax
	mov	%rax, 40(%rsp)		# vector width in bytes
	mov	\MS, %r15		# i = m
	mov	\Xr, %rdi		# &X[i][0]
	mov	\Or, %rdx		# &OUT[i][0]
.Lmm_i\@:
	xor	%r8d, %r8d		# column byte offset j*8
.Lmm_vec\@:
	cmpq	40(%rsp), %r8
	jae	.Lmm_tail\@
	vxorpd	%ymm0, %ymm0, %ymm0	# acc for OUT[i][j..j+3]
	lea	(\Yr,%r8), %rcx		# &Y[0][j]
	mov	%rdi, %rsi		# &X[i][0]
	mov	48(%rsp), %rax		# k byte count
.Lmm_k\@:
	vbroadcastsd (%rsi), %ymm1	# X[i][k]
	vmovupd	(%rcx), %ymm2		# Y[k][j..j+3]
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	add	56(%rsp), %rcx		# next row of Y
	add	\$8, %rsi
	sub	\$8, %rax
	jnz	.Lmm_k\@
	vmovupd	%ymm0, (%rdx,%r8)
	add	\$32, %r8
	jmp	.Lmm_vec\@
.Lmm_tail\@:				# remaining (n & 3) columns
	cmpq	56(%rsp), %r8
	jae	.Lmm_next\@
	vxorpd	%xmm0, %xmm0, %xmm0
	lea	(\Yr,%r8), %rcx		# &Y[0][j]
	mov	%rdi, %rsi		# &X[i][0]
	mov	48(%rsp), %rax
.Lmm_ks\@:
	vmovsd	(%rsi), %xmm1
	vmulsd	(%rcx), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	add	56(%rsp), %rcx
	add	\$8, %rsi
	sub	\$8, %rax
	jnz	.Lmm_ks\@
	vmovsd	%xmm0, (%rdx,%r8)
	add	\$8, %r8
	jmp	.Lmm_tail\@
.Lmm_next\@:
	add	48(%rsp), %rdi		# next row of X
	add	56(%rsp), %rdx		# next row of OUT
	dec	%r15
	jnz	.Lmm_i\@
	.endm

mm3:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	# after 5 pushes the stack arguments are at 48..88(%rsp)
	mov	48(%rsp), %r10		# A
	mov	56(%rsp), %r11		# B
	mov	64(%rsp), %rbx		# F
	mov	72(%rsp), %r12		# C
	mov	80(%rsp), %r13		# D
	mov	88(%rsp), %r14		# G

	sub	\$64, %rsp
	mov	%rdi, 0(%rsp)		# ni
	mov	%rsi, 8(%rsp)		# nj
	mov	%rdx, 16(%rsp)		# nk
	mov	%rcx, 24(%rsp)		# nl
	mov	%r8,  32(%rsp)		# nm

	# E = A * B   : (ni x nk) * (nk x nj)
	MMUL	%r10, %r11, %r9,  0(%rsp), 16(%rsp), 8(%rsp)
	# F = C * D   : (nj x nm) * (nm x nl)
	MMUL	%r12, %r13, %rbx, 8(%rsp), 32(%rsp), 24(%rsp)
	# G = E * F   : (ni x nj) * (nj x nl)
	MMUL	%r9, %rbx, %r14,  0(%rsp), 8(%rsp), 24(%rsp)

	add	\$64, %rsp
	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret
	.size	mm3, .-mm3
	.section .note.GNU-stack,"",@progbits
