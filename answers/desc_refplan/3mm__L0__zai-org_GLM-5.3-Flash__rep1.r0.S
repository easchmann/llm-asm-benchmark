# mm3.S - GNU assembler, AT&T syntax, x86-64 Linux (System V)
# Computes G = (A*B) * (C*D) using E and F as scratch:
#   E = A*B   (ni x nk) * (nk x nj) -> ni x nj
#   F = C*D   (nj x nm) * (nm x nl) -> nj x nl
#   G = E*F   (ni x nj) * (nj x nl) -> ni x nl

	.text
	.globl	mm3
	.type	mm3, @function

# MATMUL tag, pp, qq, rr, mX, mY, mZ
#   Computes X = Y * Z where X is p x q, Y is p x r, Z is r x q.
#   pp in a register (p), qq in a register (q), rr in a register (r),
#   mX/mY/mZ are register or memory operands holding the base pointers.
# Register usage per plan:
#   rbx = i (row index of X/Y),  r13 = &X[i][0] (advances 8*q/row),
#   r14 = &Y[i][0] (advances 8*r/row),  rbp = k,  r15 = &Z[k][0] (advances 8*q),
#   r12 = Z base,  rax = j,  r10 = q & -4 (vector limit),  r11 = scratch,
#   ymm0 = broadcast of Y[i][k],  ymm1/ymm2 = temporaries.
	.macro	MATMUL	tag, pp, qq, rr, mX, mY, mZ
	movq	\qq, %r10
	andq	$-4, %r10
	movq	\mX, %r13
	movq	\mY, %r14
	movq	\mZ, %r12
	xorl	%ebx, %ebx
\tag\()_row:
	cmpq	\pp, %rbx
	jae	\tag\()_done
# --- zero row i of X ---
	vxorps	%ymm1, %ymm1, %ymm1
	xorl	%eax, %eax
\tag\()_zi:
	cmpq	%r10, %rax
	jae	\tag\()_zt
	vmovups	%ymm1, (%r13, %rax, 8)
	addq	$4, %rax
	jmp	\tag\()_zi
\tag\()_zt:
	cmpq	\qq, %rax
	jae	\tag\()_zd
	vmovsd	%xmm1, (%r13, %rax, 8)
	incq	%rax
	jmp	\tag\()_zt
\tag\()_zd:
# --- accumulate row i over k ---
	movq	\qq, %r11
	shlq	$3, %r11
	movq	%r12, %r15
	xorl	%ebp, %ebp
\tag\()_k:
	cmpq	\rr, %rbp
	jae	\tag\()_kd
	vbroadcastsd	(%r14, %rbp, 8), %ymm0
	xorl	%eax, %eax
\tag\()_jv:
	cmpq	%r10, %rax
	jae	\tag\()_jt
	vmovups	(%r13, %rax, 8), %ymm1
	vmulpd	(%r15, %rax, 8), %ymm0, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovups	%ymm1, (%r13, %rax, 8)
	addq	$4, %rax
	jmp	\tag\()_jv
\tag\()_jt:
	cmpq	\qq, %rax
	jae	\tag\()_jd
	vmovsd	(%r13, %rax, 8), %xmm1
	vmulsd	(%r15, %rax, 8), %xmm0, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%r13, %rax, 8)
	incq	%rax
	jmp	\tag\()_jt
\tag\()_jd:
	incq	%rbp
	addq	%r11, %r15
	jmp	\tag\()_k
\tag\()_kd:
	addq	%r11, %r13		# X row advance: 8*q
	movq	\rr, %r11
	shlq	$3, %r11
	addq	%r11, %r14		# Y row advance: 8*r
	incq	%rbx
	jmp	\tag\()_row
\tag\()_done:
	.endm

mm3:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	# On entry: ni=rdi nj=rsi nk=rdx nl=rcx nm=r8 E=r9
	# Stack args after 6 pushes:
	#   A=56(%rsp) B=64(%rsp) F=72(%rsp) C=80(%rsp) D=88(%rsp) G=96(%rsp)
	#   (saved rbx at 0(%rsp), ..., saved r15 at 40(%rsp), ret addr at 48(%rsp))

	# a) E = A * B : p=ni, q=nj, r=nk
	MATMUL	a, %rdi, %rsi, %rdx, %r9, 56(%rsp), 64(%rsp)

	# b) F = C * D : p=nj, q=nl, r=nm   (must finish before product c)
	MATMUL	b, %rsi, %rcx, %r8, 72(%rsp), 80(%rsp), 88(%rsp)

	# c) G = E * F : p=ni, q=nl, r=nj
	MATMUL	c, %rdi, %rcx, %rsi, 96(%rsp), %r9, 72(%rsp)

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	vzeroupper
	ret
	.size	mm3, . - mm3
