# mm3: three chained matrix multiplies
#   E = A * B   (ni x nk) * (nk x nj) -> (ni x nj)
#   F = C * D   (nj x nm) * (nm x nl) -> (nj x nl)
#   G = E * F   (ni x nj) * (nj x nl) -> (ni x nl)
#
# System V AMD64:
#   rdi=ni  rsi=nj  rdx=nk  rcx=nl  r8=nm  r9=E
#   stack:  A, B, F, C, D, G
#
# Vectorization is along output columns j (AVX, 4 doubles per YMM).
# For each row i and block of 4 columns: acc[j..j+3] = sum_k X[i][k]*Y[k][j..j+3].
# k-order and mul-then-add rounding match the reference C code exactly
# (no FMA, no reassociation).

	.text

	# ------------------------------------------------------------------
	# MULK rows_off, cols_off, inner_off, xsrc, ysrc, zsrc
	#   rows_off/cols_off/inner_off: offsets into the local frame (%rsp based)
	#   xsrc/ysrc/zsrc: full memory operands holding 64-bit pointers
	#
	# Register map inside the kernel:
	#   r12=rows  r13=cols  r14=inner  r15=cols*8  rbx=inner*8
	#   rsi=cols4 (cols rounded down to multiple of 4)
	#   rdi=Xrow  r11=Y base  rdx=Zrow  r8=i countdown
	#   r9=j  r10=k countdown  rcx=Xk  rax=Yk
	#   ymm0=acc  ymm1=product  ymm2=broadcast of X[i][k]
	# ------------------------------------------------------------------
	.macro MULK rows_off, cols_off, inner_off, xsrc, ysrc, zsrc
	movq	\rows_off(%rsp), %r12		# rows
	movq	\cols_off(%rsp), %r13		# cols
	movq	\inner_off(%rsp), %r14		# inner
	leaq	0(,%r13,8), %r15		# r15 = cols * 8  (Y/Z row stride)
	leaq	0(,%r14,8), %rbx		# rbx = inner * 8 (X row stride)
	movq	%r13, %rsi
	andq	$-4, %rsi			# rsi = cols & ~3
	movq	\xsrc, %rdi			# rdi = Xrow = &X[0][0]
	movq	\ysrc, %r11			# r11 = Y base
	movq	\zsrc, %rdx			# rdx = Zrow = &Z[0][0]
	movq	%r12, %r8			# i countdown (rows >= 1)

.Li\@:
	xorl	%r9d, %r9d			# j = 0

	# ---- vector column loop: j in [0, cols) step 4, while j < cols4 ----
.Lvec\@:
	cmpq	%rsi, %r9
	jge	.Lscal\@
	vxorpd	%ymm0, %ymm0, %ymm0		# acc = 0
	movq	%rdi, %rcx			# Xk  = &X[i][0]
	leaq	(%r11,%r9,8), %rax		# Yk  = &Y[0][j]
	movq	%r14, %r10			# k countdown (inner >= 1)
.Lkvec\@:
	vbroadcastsd (%rcx), %ymm2		# X[i][k] in all 4 lanes
	vmulpd	(%rax), %ymm2, %ymm1		# ymm1 = X[i][k] * Y[k][j..j+3]
	vaddpd	%ymm1, %ymm0, %ymm0		# acc += product
	addq	$8, %rcx			# next X column
	addq	%r15, %rax			# next Y row, same columns
	subq	$1, %r10
	jne	.Lkvec\@
	vmovupd	%ymm0, (%rdx,%r9,8)		# Z[i][j..j+3] = acc
	addq	$4, %r9
	jmp	.Lvec\@

	# ---- scalar remainder loop: j in [cols4, cols) step 1 ----
.Lscal\@:
	cmpq	%r13, %r9
	jge	.Lrow\@
	vxorpd	%xmm0, %xmm0, %xmm0		# acc = 0
	movq	%rdi, %rcx			# Xk  = &X[i][0]
	leaq	(%r11,%r9,8), %rax		# Yk  = &Y[0][j]
	movq	%r14, %r10			# k countdown (inner >= 1)
.Lkscal\@:
	vmovsd	(%rcx), %xmm2			# X[i][k]
	vmulsd	(%rax), %xmm2, %xmm1		# xmm1 = X[i][k] * Y[k][j]
	vaddsd	%xmm1, %xmm0, %xmm0		# acc += product
	addq	$8, %rcx
	addq	%r15, %rax
	subq	$1, %r10
	jne	.Lkscal\@
	vmovsd	%xmm0, (%rdx,%r9,8)		# Z[i][j] = acc
	addq	$1, %r9
	jmp	.Lscal\@

.Lrow\@:
	addq	%rbx, %rdi			# next X row
	addq	%r15, %rdx			# next Z row
	subq	$1, %r8
	jne	.Li\@
	.endm

	.globl	mm3
	.type	mm3, @function
mm3:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$56, %rsp			# locals; rsp now 16-byte aligned

	# stack arguments after prologue:
	#   [rbp+16]=A [rbp+24]=B [rbp+32]=F [rbp+40]=C [rbp+48]=D [rbp+56]=G
	# spill register arguments into the local frame:
	movq	%rdi, 0(%rsp)			# ni
	movq	%rsi, 8(%rsp)			# nj
	movq	%rdx, 16(%rsp)			# nk
	movq	%rcx, 24(%rsp)			# nl
	movq	%r8, 32(%rsp)			# nm
	movq	%r9, 40(%rsp)			# E

	# Phase 1: E = A * B,  rows=ni cols=nj inner=nk, X=A  Y=B  Z=E
	MULK	0, 8, 16, 16(%rbp), 24(%rbp), 40(%rsp)

	# Phase 2: F = C * D,  rows=nj cols=nl inner=nm, X=C  Y=D  Z=F
	MULK	8, 24, 32, 40(%rbp), 48(%rbp), 32(%rbp)

	# Phase 3: G = E * F,  rows=ni cols=nl inner=nj, X=E  Y=F  Z=G
	MULK	0, 24, 8, 40(%rsp), 32(%rbp), 56(%rbp)

	vzeroupper
	addq	$56, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	mm3, .-mm3

	.section .note.GNU-stack,"",@progbits
