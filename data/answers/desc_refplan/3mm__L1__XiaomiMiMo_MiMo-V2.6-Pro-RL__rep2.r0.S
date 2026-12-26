	.text
	.globl	mm3
	.type	mm3, @function
mm3:
	# ---------------------------------------------------------------
	# System V arguments:
	#   %rdi = ni   %rsi = nj   %rdx = nk   %rcx = nl   %r8 = nm
	#   %r9  = E
	#   stack: 8(%rsp)=A 16(%rsp)=B 24(%rsp)=F 32(%rsp)=C 40(%rsp)=D 48(%rsp)=G
	# ---------------------------------------------------------------
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	# after the six pushes:
	#   56(%rsp)=A  64(%rsp)=B  72(%rsp)=F
	#   80(%rsp)=C  88(%rsp)=D  96(%rsp)=G
	#
	# The sizes stay in %rdi,%rsi,%rdx,%rcx,%r8 for the whole function
	# and %r9 keeps the base of E.
	#
	# Common loop skeleton for X = Y * Z (X is p x q, Y is p x r, Z is r x q):
	#   %r11 = 8*q   (row stride of X and of Z)
	#   %r10 = (q & -4)*8   (byte length of the vectorised part)
	#   %r13 = current row of X
	#   %r14 = current element of row i of Y   (advances by 8 per k)
	#   %rbp = end of row i of Y
	#   %r12 = base of Z, %r15 = current row of Z
	#   %rbx = i, %rax = byte offset inside the current row

	# =======================================================================
	# E = A * B :  p = ni (%rdi), r = nk (%rdx), q = nj (%rsi)
	# =======================================================================
	movq	%rsi, %r11
	shlq	$3, %r11		# r11 = 8*nj
	movq	%r11, %r10
	andq	$-32, %r10		# r10 = (nj & -4) * 8
	movq	%r9, %r13		# row of E
	movq	56(%rsp), %r14		# row of A
	movq	64(%rsp), %r12		# base of B
	xorq	%rbx, %rbx		# i = 0

.L1row:
	cmpq	%rdi, %rbx
	jae	.L1done

	# zero row i of E
	vxorpd	%ymm0, %ymm0, %ymm0
	xorq	%rax, %rax
.L1zv:
	cmpq	%r10, %rax
	jae	.L1zs
	vmovupd	%ymm0, (%r13,%rax)
	addq	$32, %rax
	jmp	.L1zv
.L1zs:
	cmpq	%r11, %rax
	jae	.L1zd
	movq	$0, (%r13,%rax)
	addq	$8, %rax
	jmp	.L1zs

.L1zd:
	movq	%r12, %r15		# row k of B
	leaq	(%r14,%rdx,8), %rbp	# end of row i of A
.L1k:
	cmpq	%rbp, %r14
	jae	.L1rn
	vbroadcastsd (%r14), %ymm0	# A[i][k] in all four lanes
	addq	$8, %r14
	xorq	%rax, %rax
.L1jv:
	cmpq	%r10, %rax
	jae	.L1js
	vmovupd	(%r15,%rax), %ymm1	# B[k][j..j+3]
	vmulpd	%ymm1, %ymm0, %ymm1
	vaddpd	(%r13,%rax), %ymm1, %ymm1
	vmovupd	%ymm1, (%r13,%rax)
	addq	$32, %rax
	jmp	.L1jv
.L1js:
	cmpq	%r11, %rax
	jae	.L1kn
	vmovsd	(%r15,%rax), %xmm2
	vmulsd	%xmm2, %xmm0, %xmm2
	vaddsd	(%r13,%rax), %xmm2, %xmm2
	vmovsd	%xmm2, (%r13,%rax)
	addq	$8, %rax
	jmp	.L1js
.L1kn:
	addq	%r11, %r15		# next row of B
	jmp	.L1k

.L1rn:
	addq	%r11, %r13		# next row of E
	incq	%rbx
	jmp	.L1row
.L1done:

	# =======================================================================
	# F = C * D :  p = nj (%rsi), r = nm (%r8), q = nl (%rcx)
	# =======================================================================
	movq	%rcx, %r11
	shlq	$3, %r11		# r11 = 8*nl
	movq	%r11, %r10
	andq	$-32, %r10		# r10 = (nl & -4) * 8
	movq	72(%rsp), %r13		# row of F
	movq	80(%rsp), %r14		# row of C
	movq	88(%rsp), %r12		# base of D
	xorq	%rbx, %rbx		# i = 0

.L2row:
	cmpq	%rsi, %rbx
	jae	.L2done

	# zero row i of F
	vxorpd	%ymm0, %ymm0, %ymm0
	xorq	%rax, %rax
.L2zv:
	cmpq	%r10, %rax
	jae	.L2zs
	vmovupd	%ymm0, (%r13,%rax)
	addq	$32, %rax
	jmp	.L2zv
.L2zs:
	cmpq	%r11, %rax
	jae	.L2zd
	movq	$0, (%r13,%rax)
	addq	$8, %rax
	jmp	.L2zs

.L2zd:
	movq	%r12, %r15		# row k of D
	leaq	(%r14,%r8,8), %rbp	# end of row i of C
.L2k:
	cmpq	%rbp, %r14
	jae	.L2rn
	vbroadcastsd (%r14), %ymm0	# C[i][k]
	addq	$8, %r14
	xorq	%rax, %rax
.L2jv:
	cmpq	%r10, %rax
	jae	.L2js
	vmovupd	(%r15,%rax), %ymm1	# D[k][j..j+3]
	vmulpd	%ymm1, %ymm0, %ymm1
	vaddpd	(%r13,%rax), %ymm1, %ymm1
	vmovupd	%ymm1, (%r13,%rax)
	addq	$32, %rax
	jmp	.L2jv
.L2js:
	cmpq	%r11, %rax
	jae	.L2kn
	vmovsd	(%r15,%rax), %xmm2
	vmulsd	%xmm2, %xmm0, %xmm2
	vaddsd	(%r13,%rax), %xmm2, %xmm2
	vmovsd	%xmm2, (%r13,%rax)
	addq	$8, %rax
	jmp	.L2js
.L2kn:
	addq	%r11, %r15		# next row of D
	jmp	.L2k

.L2rn:
	addq	%r11, %r13		# next row of F
	incq	%rbx
	jmp	.L2row
.L2done:

	# =======================================================================
	# G = E * F :  p = ni (%rdi), r = nj (%rsi), q = nl (%rcx)
	# =======================================================================
	movq	%rcx, %r11
	shlq	$3, %r11		# r11 = 8*nl
	movq	%r11, %r10
	andq	$-32, %r10		# r10 = (nl & -4) * 8
	movq	96(%rsp), %r13		# row of G
	movq	%r9, %r14		# row of E
	movq	72(%rsp), %r12		# base of F
	xorq	%rbx, %rbx		# i = 0

.L3row:
	cmpq	%rdi, %rbx
	jae	.L3done

	# zero row i of G
	vxorpd	%ymm0, %ymm0, %ymm0
	xorq	%rax, %rax
.L3zv:
	cmpq	%r10, %rax
	jae	.L3zs
	vmovupd	%ymm0, (%r13,%rax)
	addq	$32, %rax
	jmp	.L3zv
.L3zs:
	cmpq	%r11, %rax
	jae	.L3zd
	movq	$0, (%r13,%rax)
	addq	$8, %rax
	jmp	.L3zs

.L3zd:
	movq	%r12, %r15		# row k of F
	leaq	(%r14,%rsi,8), %rbp	# end of row i of E
.L3k:
	cmpq	%rbp, %r14
	jae	.L3rn
	vbroadcastsd (%r14), %ymm0	# E[i][k]
	addq	$8, %r14
	xorq	%rax, %rax
.L3jv:
	cmpq	%r10, %rax
	jae	.L3js
	vmovupd	(%r15,%rax), %ymm1	# F[k][j..j+3]
	vmulpd	%ymm1, %ymm0, %ymm1
	vaddpd	(%r13,%rax), %ymm1, %ymm1
	vmovupd	%ymm1, (%r13,%rax)
	addq	$32, %rax
	jmp	.L3jv
.L3js:
	cmpq	%r11, %rax
	jae	.L3kn
	vmovsd	(%r15,%rax), %xmm2
	vmulsd	%xmm2, %xmm0, %xmm2
	vaddsd	(%r13,%rax), %xmm2, %xmm2
	vmovsd	%xmm2, (%r13,%rax)
	addq	$8, %rax
	jmp	.L3js
.L3kn:
	addq	%r11, %r15		# next row of F
	jmp	.L3k

.L3rn:
	addq	%r11, %r13		# next row of G
	incq	%rbx
	jmp	.L3row
.L3done:

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	mm3, .-mm3
	.section	.note.GNU-stack,"",@progbits
