	.text
	.p2align	4

# In-place row-major matrix multiply:
#   OUT[N x M] = LHS[N x K] * RHS[K x M]
#
# Register interface to this inlined macro:
#   rdi = N
#   rsi = M
#   rdx = K
#   r8  = LHS
#   r9  = RHS
#   rbx = OUT
#
# Clobbers: rax, rcx, r10, r12, r13, r14, r15, ymm0-ymm2.
	.macro MATMUL_AVX_MM3
	movq	%r8, %r14		# current LHS row
	movq	%rbx, %r15		# current OUT row
	xorl	%r10d, %r10d		# i = 0

.Louter\@:
	movq	%r9, %rax		# RHS row 0

	# k = 0: write A[i,0] * B[0,j], rather than adding to
	# whatever OUT initially contains.
	vbroadcastsd	(%r14), %ymm0
	xorl	%r12d, %r12d		# j = 0
	movq	%rsi, %rcx
	andq	$-4, %rcx		# largest multiple of 4 <= M

.Linit_vector\@:
	cmpq	%rcx, %r12
	jae	.Linit_scalar\@
	vmovupd	(%rax,%r12,8), %ymm1
	vmulpd	%ymm1, %ymm0, %ymm1
	vmovupd	%ymm1, (%r15,%r12,8)
	addq	$4, %r12
	jmp	.Linit_vector\@

.Linit_scalar\@:
	cmpq	%rsi, %r12
	jae	.Linit_done\@
	vmovsd	(%rax,%r12,8), %xmm1
	vmulsd	%xmm1, %xmm0, %xmm1
	vmovsd	%xmm1, (%r15,%r12,8)
	incq	%r12
	jmp	.Linit_scalar\@

.Linit_done\@:
	movl	$1, %r13d		# k = 1
	cmpq	%rdx, %r13
	jae	.Lnext_row\@

.Lk_loop\@:
	# Advance to RHS row k.
	leaq	(%rax,%rsi,8), %rax
	vbroadcastsd	(%r14,%r13,8), %ymm0
	xorl	%r12d, %r12d		# j = 0
	movq	%rsi, %rcx
	andq	$-4, %rcx

.Lacc_vector\@:
	cmpq	%rcx, %r12
	jae	.Lacc_scalar\@
	vmovupd	(%rax,%r12,8), %ymm1
	vmovupd	(%r15,%r12,8), %ymm2
	vmulpd	%ymm1, %ymm0, %ymm1
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%r15,%r12,8)
	addq	$4, %r12
	jmp	.Lacc_vector\@

.Lacc_scalar\@:
	cmpq	%rsi, %r12
	jae	.Lacc_done\@
	vmovsd	(%rax,%r12,8), %xmm1
	vmovsd	(%r15,%r12,8), %xmm2
	vmulsd	%xmm1, %xmm0, %xmm1
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%r15,%r12,8)
	incq	%r12
	jmp	.Lacc_scalar\@

.Lacc_done\@:
	incq	%r13
	cmpq	%rdx, %r13
	jb	.Lk_loop\@

.Lnext_row\@:
	# LHS rows have K elements; OUT rows have M elements.
	leaq	(%r14,%rdx,8), %r14
	leaq	(%r15,%rsi,8), %r15
	incq	%r10
	cmpq	%rdi, %r10
	jb	.Louter\@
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
	subq	$96, %rsp

	# Register arguments.
	movq	%rdi, -48(%rbp)		# ni
	movq	%rsi, -56(%rbp)		# nj
	movq	%rdx, -64(%rbp)		# nk
	movq	%rcx, -72(%rbp)		# nl
	movq	%r8,  -80(%rbp)		# nm
	movq	%r9,  -88(%rbp)		# E

	# Stack arguments, in declaration order: A, B, F, C, D, G.
	movq	16(%rbp), %rax
	movq	%rax, -96(%rbp)		# A
	movq	24(%rbp), %rax
	movq	%rax, -104(%rbp)	# B
	movq	32(%rbp), %rax
	movq	%rax, -112(%rbp)	# F
	movq	40(%rbp), %rax
	movq	%rax, -120(%rbp)	# C
	movq	48(%rbp), %rax
	movq	%rax, -128(%rbp)	# D
	movq	56(%rbp), %rax
	movq	%rax, -136(%rbp)	# G

	# E[ni x nj] = A[ni x nk] * B[nk x nj].
	movq	-48(%rbp), %rdi		# N = ni
	movq	-56(%rbp), %rsi		# M = nj
	movq	-64(%rbp), %rdx		# K = nk
	movq	-96(%rbp), %r8		# LHS = A
	movq	-104(%rbp), %r9		# RHS = B
	movq	-88(%rbp), %rbx		# OUT = E
	MATMUL_AVX_MM3

	# F[nj x nl] = C[nj x nm] * D[nm x nl].
	movq	-56(%rbp), %rdi		# N = nj
	movq	-72(%rbp), %rsi		# M = nl
	movq	-80(%rbp), %rdx		# K = nm
	movq	-120(%rbp), %r8		# LHS = C
	movq	-128(%rbp), %r9		# RHS = D
	movq	-112(%rbp), %rbx	# OUT = F
	MATMUL_AVX_MM3

	# G[ni x nl] = E[ni x nj] * F[nj x nl].
	movq	-48(%rbp), %rdi		# N = ni
	movq	-72(%rbp), %rsi		# M = nl
	movq	-56(%rbp), %rdx		# K = nj
	movq	-88(%rbp), %r8		# LHS = E
	movq	-112(%rbp), %r9		# RHS = F
	movq	-136(%rbp), %rbx	# OUT = G
	MATMUL_AVX_MM3

	vzeroupper

	addq	$96, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	leave
	ret
	.size	mm3, .-mm3

	.section .note.GNU-stack,"",@progbits
