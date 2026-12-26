/* void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 * Computes E = A*B, F = C*D, G = E*F (row-major matrices).
 *
 * Entry:  rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
 *         A,B,F,C,D,G at 8,16,24,32,40,48(%rsp)
 * After pushing 6 callee-saved registers they are at
 *         56,64,72,80,88,96(%rsp).
 */

	.text
	.globl	mm3
	.type	mm3, @function

/*
 * MATMUL: X = Y * Z, X is P x Q, Y is P x R, Z is R x Q, row-major.
 *   Xs, Ys, Zs : pointer operands (register or stack slot)
 *   P, R, Q    : size registers
 * Uses: rbx = i, rbp = k, rax = j, r12 = Z base, r13 = X row ptr,
 *       r14 = Y row ptr, r15 = Z row ptr, r10 = Q & -4.
 */
.macro MATMUL Xs, Ys, Zs, P, R, Q
	mov	\Q, %r10
	and	$-4, %r10			# r10 = Q & -4
	mov	\Zs, %r12			# r12 = Z base
	mov	\Xs, %r13			# r13 = X row pointer
	mov	\Ys, %r14			# r14 = Y row pointer
	xor	%ebx, %ebx			# i = 0
.Lrow\@:
	cmp	\P, %rbx
	jge	.Lend\@

	/* zero X[i][0..Q); final contents of X are undefined */
	vxorpd	%ymm2, %ymm2, %ymm2
	xor	%eax, %eax			# j = 0
.Lzvec\@:
	cmp	%r10, %rax
	jge	.Lztail\@
	vmovupd	%ymm2, (%r13,%rax,8)
	add	$4, %rax
	jmp	.Lzvec\@
.Lztail\@:
	cmp	\Q, %rax
	jge	.Lzdone\@
	vmovsd	%xmm2, (%r13,%rax,8)
	inc	%rax
	jmp	.Lztail\@
.Lzdone\@:

	/* for k in [0,R): X[i][:] += Y[i][k] * Z[k][:] */
	mov	%r12, %r15			# r15 = Z row pointer
	xor	%ebp, %ebp			# k = 0
.Lk\@:
	cmp	\R, %rbp
	jge	.Lkdone\@
	vbroadcastsd (%r14,%rbp,8), %ymm0	# ymm0 = Y[i][k]
	xor	%eax, %eax			# j = 0
.Ljvec\@:
	cmp	%r10, %rax
	jge	.Ljtail\@
	vmovupd	(%r13,%rax,8), %ymm1
	vmulpd	(%r15,%rax,8), %ymm0, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%r13,%rax,8)
	add	$4, %rax
	jmp	.Ljvec\@
.Ljtail\@:
	cmp	\Q, %rax
	jge	.Ljdone\@
	vmovsd	(%r13,%rax,8), %xmm1
	vmulsd	(%r15,%rax,8), %xmm0, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%r13,%rax,8)
	inc	%rax
	jmp	.Ljtail\@
.Ljdone\@:
	lea	(%r15,\Q,8), %r15		# Z row pointer += Q
	inc	%rbp
	jmp	.Lk\@
.Lkdone\@:
	lea	(%r13,\Q,8), %r13		# X row pointer += Q
	lea	(%r14,\R,8), %r14		# Y row pointer += R
	inc	%rbx
	jmp	.Lrow\@
.Lend\@:
.endm

mm3:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	/* E = A * B : (ni x nk) * (nk x nj) */
	MATMUL	%r9, 56(%rsp), 64(%rsp), %rdi, %rdx, %rsi

	/* F = C * D : (nj x nm) * (nm x nl) */
	MATMUL	72(%rsp), 80(%rsp), 88(%rsp), %rsi, %r8, %rcx

	/* G = E * F : (ni x nj) * (nj x nl) */
	MATMUL	96(%rsp), %r9, 72(%rsp), %rdi, %rsi, %rcx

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
