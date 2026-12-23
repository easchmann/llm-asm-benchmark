## mm3.S -- G = (A*B) * (C*D) with E, F as scratch intermediates
##
## void mm3(long ni, long nj, long nk, long nl, long nm,
##          double *E, const double *A, const double *B,
##          double *F, const double *C, const double *D, double *G)
##
## System V:  ni=rdi nj=rsi nk=rdx nl=rcx nm=r8 E=r9
##            A, B, F, C, D, G on the stack
## After pushing rbx, rbp, r12-r15 (48 bytes):
##            A=56(%rsp) B=64(%rsp) F=72(%rsp) C=80(%rsp) D=88(%rsp) G=96(%rsp)

	.text
	.globl	mm3
	.type	mm3, @function

## --------------------------------------------------------------------
## One product X = Y * Z :  X is p x q, Y is p x r, Z is r x q,
## all row-major arrays of double.  Since the contents of X are
## undefined, each row of X is zeroed before accumulation.
##
## Register use inside a product:
##   rbx = i (row index)            r13 = p, compared against \PREG
##   r13 = &X[i][0] (row pointer)   r14 = &Y[i][0] (row pointer)
##   rbp = k (inner index)          r15 = &Z[k][0] (row pointer)
##   r12 = base of Z                rax = j (column index)
##   r10 = q & -4 (vector loop bound)
##   ymm0 = broadcast of Y[i][k], ymm1/ymm2 = temporaries
## --------------------------------------------------------------------
	.macro	MATMUL	PREG, RREG, QREG, XLOC, YLOC, ZLOC
	movq	\XLOC, %r13		# X
	movq	\YLOC, %r14		# Y
	movq	\ZLOC, %r12		# Z
	movq	\QREG, %r10
	andq	$-4, %r10		# r10 = q & -4
	xorl	%ebx, %ebx		# i = 0
1:					# row loop: X[i][:] = 0
	vxorpd	%ymm1, %ymm1, %ymm1
	xorl	%eax, %eax		# j = 0
2:	cmpq	%r10, %rax		# vector zeroing, 4 doubles/iter
	jge	3f
	vmovupd	%ymm1, (%r13,%rax,8)
	addq	$4, %rax
	jmp	2b
3:	cmpq	\QREG, %rax		# scalar tail of the zeroing
	jge	4f
	vmovsd	%xmm1, (%r13,%rax,8)
	addq	$1, %rax
	jmp	3b
4:					# accumulate over k:
	movq	%r12, %r15		#   restart at Z[0][0] for this row
	xorl	%ebp, %ebp		#   k = 0
5:	cmpq	\RREG, %rbp
	jge	8f
	vbroadcastsd (%r14,%rbp,8), %ymm0	# ymm0 = Y[i][k] (all 4 lanes)
	xorl	%eax, %eax		#   j = 0
6:	cmpq	%r10, %rax		#   X[i][j..j+3] += Y[i][k]*Z[k][j..j+3]
	jge	7f
	vmovupd	(%r15,%rax,8), %ymm2
	vmulpd	%ymm2, %ymm0, %ymm2
	vmovupd	(%r13,%rax,8), %ymm1
	vaddpd	%ymm1, %ymm2, %ymm1
	vmovupd	%ymm1, (%r13,%rax,8)
	addq	$4, %rax
	jmp	6b
7:	cmpq	\QREG, %rax		#   scalar tail
	jge	9f
	vmovsd	(%r15,%rax,8), %xmm2
	vmulsd	%xmm2, %xmm0, %xmm2
	vmovsd	(%r13,%rax,8), %xmm1
	vaddsd	%xmm1, %xmm2, %xmm1
	vmovsd	%xmm1, (%r13,%rax,8)
	addq	$1, %rax
	jmp	7b
9:
	leaq	(%r15,\QREG,8), %r15	# &Z[k+1][0]
	addq	$1, %rbp		# k++
	jmp	5b
8:
	leaq	(%r13,\QREG,8), %r13	# &X[i+1][0]
	leaq	(%r14,\RREG,8), %r14	# &Y[i+1][0]
	addq	$1, %rbx		# i++
	cmpq	\PREG, %rbx
	jl	1b
	.endm

mm3:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# E = A * B :  p=ni (rdi), r=nk (rdx), q=nj (rsi)
	MATMUL	%rdi, %rdx, %rsi, %r9, 56(%rsp), 64(%rsp)

	# F = C * D :  p=nj (rsi), r=nm (r8),  q=nl (rcx)
	MATMUL	%rsi, %r8,  %rcx, 72(%rsp), 80(%rsp), 88(%rsp)

	# G = E * F :  p=ni (rdi), r=nj (rsi), q=nl (rcx)
	MATMUL	%rdi, %rsi, %rcx, 96(%rsp), %r9, 72(%rsp)

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	vzeroupper
	ret
	.size	mm3, .-mm3

	.section	.note.GNU-stack,"",@progbits
