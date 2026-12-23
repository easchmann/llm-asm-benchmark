	.text
	.globl	mm3
	.type	mm3, @function

# ---------------------------------------------------------------------
# Macro: MMAT X, Y, Z, P, R, Q
#   X = Y * Z where X is P x Q, Y is P x R, Z is R x Q, row-major.
#   X, Y, Z are address expressions (register or stack operand) holding
#   the base pointers; P, R, Q are 64-bit registers holding the sizes.
# Register use inside the loop nest (contents of rdi/rsi/rdx/rcx/r8/r9
# are only read, never written):
#   rbx = i, r13 = &X[i][0], r14 = &Y[i][0], rbp = k,
#   r15 = &Z[k][0], r12 = Z base, rax = j, r10 = Q & -4
#   ymm0 = broadcast Y[i][k], ymm1/ymm2 = temporaries
# ---------------------------------------------------------------------
	.macro	MMAT Xsrc, Ysrc, Zsrc, Preg, Rreg, Qreg
	mov	\Xsrc, %r13
	mov	\Ysrc, %r14
	mov	\Zsrc, %r12
	mov	\Qreg, %r10
	and	$-4, %r10
	xor	%ebx, %ebx
.Li\@:
	cmp	\Preg, %rbx
	jge	.Ldone\@
	# zero row i of X (q elements): vector part then scalar tail
	xor	%eax, %eax
.Lzv\@:
	cmp	%r10, %rax
	jge	.Lzs\@
	vxorpd	%ymm1, %ymm1, %ymm1
	vmovupd	%ymm1, (%r13,%rax,8)
	add	$4, %rax
	jmp	.Lzv\@
.Lzs\@:
	cmp	\Qreg, %rax
	jge	.Lzd\@
	movq	$0, (%r13,%rax,8)
	inc	%rax
	jmp	.Lzs\@
.Lzd\@:
	# for k in [0, R): X[i][:] += Y[i][k] * Z[k][:]
	xor	%ebp, %ebp
	mov	%r12, %r15
.Lk\@:
	cmp	\Rreg, %rbp
	jge	.Lkd\@
	vbroadcastsd (%r14,%rbp,8), %ymm0
	xor	%eax, %eax
.Ljv\@:
	cmp	%r10, %rax
	jge	.Ljs\@
	vmovupd	(%r15,%rax,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%r13,%rax,8), %ymm1, %ymm1
	vmovupd	%ymm1, (%r13,%rax,8)
	add	$4, %rax
	jmp	.Ljv\@
.Ljs\@:
	cmp	\Qreg, %rax
	jge	.Ljd\@
	vmovsd	(%r15,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%r13,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%r13,%rax,8)
	inc	%rax
	jmp	.Ljs\@
.Ljd\@:
	inc	%rbp
	lea	(%r15,\Qreg,8), %r15
	jmp	.Lk\@
.Lkd\@:
	inc	%rbx
	lea	(%r13,\Qreg,8), %r13
	lea	(%r14,\Rreg,8), %r14
	jmp	.Li\@
.Ldone\@:
	.endm

# ---------------------------------------------------------------------
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
# on entry: A=8(%rsp) B=16(%rsp) F=24(%rsp) C=32(%rsp) D=40(%rsp) G=48(%rsp)
# after 6 pushes: A=56(%rsp) B=64(%rsp) F=72(%rsp) C=80(%rsp) D=88(%rsp) G=96(%rsp)
# ---------------------------------------------------------------------
mm3:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	# E = A * B : p=ni(rdi) r=nk(rdx) q=nj(rsi)
	MMAT	%r9, 56(%rsp), 64(%rsp), %rdi, %rdx, %rsi

	# F = C * D : p=nj(rsi) r=nm(r8) q=nl(rcx)
	MMAT	72(%rsp), 80(%rsp), 88(%rsp), %rsi, %r8, %rcx

	# G = E * F : p=ni(rdi) r=nj(rsi) q=nl(rcx)
	MMAT	96(%rsp), %r9, 72(%rsp), %rdi, %rsi, %rcx

	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	vzeroupper
	ret
	.size	mm3, .-mm3

	.section	.note.GNU-stack,"",@progbits
