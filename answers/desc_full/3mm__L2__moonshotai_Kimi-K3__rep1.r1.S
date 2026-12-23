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
	movq	\PS, %rax
	shlq	$3, %rax
	movq	%rax, 48(%rsp)		# p*8
	movq	\NS, %rax
	shlq	$3, %rax
	movq	%rax, 56(%rsp)		# n*8 (row stride of Y and OUT)
	movq	\NS, %rax
	andq	$-4, %rax
	shlq	$3, %rax
	movq	%rax, 40(%rsp)		# vector part width in bytes
	movq	\MS, %r15		# i = m
	movq	\Xr, %rdi		# &X[i][0]
	movq	\Or, %rdx		# &OUT[i][0]
.Lmm_i\@:
	xorq	%r8, %r8		# column byte offset j*8
.Lmm_vec\@:
	cmpq	40(%rsp), %r8
	jae	.Lmm_tail\@
	vxorpd	%ymm0, %ymm0, %ymm0	# acc for OUT[i][j..j+3]
	leaq	(\Yr,%r8), %rcx		# &Y[0][j]
	movq	%rdi, %rsi		# &X[i][0]
	movq	48(%rsp), %rax		# k byte count
.Lmm_k\@:
	vbroadcastsd (%rsi), %ymm1	# X[i][k]
	vmovupd	(%rcx), %ymm2		# Y[k][j..j+3]
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	56(%rsp), %rcx		# next row of Y
	addq	$8, %rsi
	subq	$8, %rax
	jnz	.Lmm_k\@
	vmovupd	%ymm0, (%rdx,%r8)
	addq	$32, %r8
	jmp	.Lmm_vec\@
.Lmm_tail\@:				# remaining (n & 3) columns
	cmpq	56(%rsp), %r8
	jae	.Lmm_next\@
	vxorpd	%xmm0, %xmm0, %xmm0
	leaq	(\Yr,%r8), %rcx		# &Y[0][j]
	movq	%rdi, %rsi		# &X[i][0]
	movq	48(%rsp), %rax
.Lmm_ks\@:
	vmovsd	(%rsi), %xmm1
	vmulsd	(%rcx), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	56(%rsp), %rcx
	addq	$8, %rsi
	subq	$8, %rax
	jnz	.Lmm_ks\@
	vmovsd	%xmm0, (%rdx,%r8)
	addq	$8, %r8
	jmp	.Lmm_tail\@
.Lmm_next\@:
	addq	48(%rsp), %rdi		# next row of X
	addq	56(%rsp), %rdx		# next row of OUT
	decq	%r15
	jnz	.Lmm_i\@
	.endm

mm3:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	# after 5 pushes the stack arguments are at 48..88(%rsp)
	movq	48(%rsp), %r10		# A
	movq	56(%rsp), %r11		# B
	movq	64(%rsp), %rbx		# F
	movq	72(%rsp), %r12		# C
	movq	80(%rsp), %r13		# D
	movq	88(%rsp), %r14		# G

	subq	$64, %rsp
	movq	%rdi, 0(%rsp)		# ni
	movq	%rsi, 8(%rsp)		# nj
	movq	%rdx, 16(%rsp)		# nk
	movq	%rcx, 24(%rsp)		# nl
	movq	%r8,  32(%rsp)		# nm

	# E = A * B   : (ni x nk) * (nk x nj)
	MMUL	%r10, %r11, %r9,  0(%rsp), 16(%rsp), 8(%rsp)
	# F = C * D   : (nj x nm) * (nm x nl)
	MMUL	%r12, %r13, %rbx, 8(%rsp), 32(%rsp), 24(%rsp)
	# G = E * F   : (ni x nj) * (nj x nl)
	MMUL	%r9, %rbx, %r14,  0(%rsp), 8(%rsp), 24(%rsp)

	addq	$64, %rsp
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	mm3, .-mm3
	.section .note.GNU-stack,"",@progbits
