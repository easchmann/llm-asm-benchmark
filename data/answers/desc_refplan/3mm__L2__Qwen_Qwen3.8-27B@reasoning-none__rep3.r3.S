	.text
	.globl mm3
	.type mm3, @function

mm3:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Original args on stack: A at 8, B at 16, F at 24, C at 32, D at 40, G at 48
	# Save them to known offsets
	movq	8(%rsp), %r11
	movq	%r11, 0(%rsp)
	movq	16(%rsp), %r11
	movq	%r11, 8(%rsp)
	movq	24(%rsp), %r11
	movq	%r11, 16(%rsp)
	movq	32(%rsp), %r11
	movq	%r11, 24(%rsp)
	movq	40(%rsp), %r11
	movq	%r11, 32(%rsp)
	movq	48(%rsp), %r11
	movq	%r11, 40(%rsp)

	# ===== Product 1: E = A * B =====
	# rdi=ni, rsi=nj, rdx=nk, r9=E
	# A = 0(%rsp), B = 8(%rsp)
	movq	%rdx, %r12		# r12 = nk
	movq	%rsi, %r13		# r13 = nj
	movq	0(%rsp), %r14		# r14 = A
	movq	8(%rsp), %r15		# r15 = B
	movq	$0, %rbx			# rbx = i

.Lp1:
	# Zero row i of E: nj doubles
	leaq	(%r9,%rbx,0), %rax		# rax = E + i*8*nj? No, need i*nj*8
	movq	%rsi, %rcx
	imulq	%rbx, %rcx
	leaq	(%r9,%rcx,8), %rax		# rax = &E[i][0]
	movq	%rsi, %rcx
	andq	$-4, %rcx
	shrq	$2, %rcx
	vpxor	%ymm0, %ymm0, %ymm0
	testq	%rcx, %rcx
	jle	.Lp1z0
	movq	%rax, %r11
.Lp1zv:
	vmovdqu	%ymm0, (%r11)
	addq	$32, %r11
	decq	%rcx
	jne	.Lp1zv
.Lp1z0:
	movq	%rsi, %rcx
	andl	$3, %ecx
	testl	%ecx, %ecx
	je	.Lp1z1
	movq	%rsi, %r11
	andq	$-4, %r11
	leaq	(%rax,%r11,8), %r11		# r11 = &E[i][nj&~3]
	movl	%ecx, %esi
.Lp1zs:
	movq	$0, (%r11)
	addq	$8, %r11
	decq	%rsi
	jne	.Lp1zs
.Lp1z1:
	# Row i of A: A + i*nk
	movq	%r12, %rcx
	imulq	%rbx, %rcx
	leaq	(%r14,%rcx,8), %rax		# rax = &A[i][0]
	# k loop
	movq	$0, %r11
.Lp1k:
	movsd	(%rax,%r11,8), %xmm0
	vbroadcastsd	%xmm0, %ymm0
	# Row k of B: B + k*nj
	movq	%r13, %rcx
	imulq	%r11, %rcx
	leaq	(%r15,%rcx,8), %r8		# r8 = &B[k][0]
	# Vector part: nj columns, 4 at a time
	movq	%r13, %rcx
	andq	$-4, %rcx
	shrq	$2, %rcx
	testq	%rcx, %rcx
	jle	.Lp1v0
	movq	%rax, %r10
	leaq	(%r9,%rbx,0), %r10
	movq	%r13, %rsi
	imulq	%rbx, %rsi
	leaq	(%r9,%rsi,8), %r10		# r10 = &E[i][0]
.Lp1v:
	vmovupd	(%r8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%r10), %ymm1, %ymm1
	vmovupd	%ymm1, (%r10)
	addq	$32, %r8
	addq	$32, %r10
	decq	%rcx
	jne	.Lp1v
.Lp1v0:
	movq	%r13, %rcx
	andl	$3, %ecx
	testl	%ecx, %ecx
	je	.Lp1v1
	movq	%r13, %r10
	andq	$-4, %r10
	leaq	(%r8,%r10,8), %r8		# r8 = &B[k][nj&~3]
	movq	%r13, %rsi
	imulq	%rbx, %rsi
	addq	%r10, %rsi
	leaq	(%r9,%rsi,8), %r10		# r10 = &E[i][nj&~3]
	movl	%ecx, %esi
.Lp1vs:
	movsd	(%r10), %xmm1
	movsd	(%r8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	%xmm1, %xmm2, %xmm1
	movsd	%xmm1, (%r10)
	addq	$8, %r10
	addq	$8, %r8
	decq	%rsi
	jne	.Lp1vs
.Lp1v1:
	incq	%r11
	cmpq	%r12, %r11
	jl	.Lp1k
	incq	%rbx
	cmpq	%rdi, %rbx
	jl	.Lp1

	# ===== Product 2: F = C * D =====
	# rsi=nj, r8=nm, rcx=nl, F=16(%rsp), C=24(%rsp), D=32(%rsp)
	movq	%rcx, %r12		# r12 = nl
	movq	%r8, %r13		# r13 = nm
	movq	24(%rsp), %r14		# r14 = C
	movq	32(%rsp), %r15		# r15 = D
	movq	16(%rsp), %r10		# r10 = F
	movq	$0, %rbx

.Lp2:
	# Zero row i of F: nl doubles
	movq	%r12, %rcx
	imulq	%rbx, %rcx
	leaq	(%r10,%rcx,8), %rax		# rax = &F[i][0]
	movq	%r12, %rcx
	andq	$-4, %rcx
	shrq	$2, %rcx
	vpxor	%ymm0, %ymm0, %ymm0
	testq	%rcx, %rcx
	jle	.Lp2z0
	movq	%rax, %r11
.Lp2zv:
	vmovdqu	%ymm0, (%r11)
	addq	$32, %r11
	decq	%rcx
	jne	.Lp2zv
.Lp2z0:
	movq	%r12, %rcx
	andl	$3, %ecx
	testl	%ecx, %ecx
	je	.Lp2z1
	movq	%r12, %r11
	andq	$-4, %r11
	leaq	(%rax,%r11,8), %r11
	movl	%ecx, %esi
.Lp2zs:
	movq	$0, (%r11)
	addq	$8, %r11
	decq	%rsi
	jne	.Lp2zs
.Lp2z1:
	# Row i of C: C + i*nm
	movq	%r13, %rcx
	imulq	%rbx, %rcx
	leaq	(%r14,%rcx,8), %rax		# rax = &C[i][0]
	movq	$0, %r11
.Lp2k:
	movsd	(%rax,%r11,8), %xmm0
	vbroadcastsd	%xmm0, %ymm0
	# Row k of D: D + k*nl
	movq	%r12, %rcx
	imulq	%r11, %rcx
	leaq	(%r15,%rcx,8), %r8		# r8 = &D[k][0]
	movq	%r12, %rcx
	andq	$-4, %rcx
	shrq	$2, %rcx
	testq	%rcx, %rcx
	jle	.Lp2v0
	movq	%r12, %rsi
	imulq	%rbx, %rsi
	leaq	(%r10,%rsi,8), %r10		# r10 = &F[i][0]
.Lp2v:
	vmovupd	(%r8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%r10), %ymm1, %ymm1
	vmovupd	%ymm1, (%r10)
	addq	$32, %r8
	addq	$32, %r10
	decq	%rcx
	jne	.Lp2v
.Lp2v0:
	movq	%r12, %rcx
	andl	$3, %ecx
	testl	%ecx, %ecx
	je	.Lp2v1
	movq	%r12, %r11
	andq	$-4, %r11
	leaq	(%r8,%r11,8), %r8
	movq	%r12, %rsi
	imulq	%rbx, %rsi
	addq	%r11, %rsi
	leaq	(%r10,%rsi,8), %r10
	movl	%ecx, %esi
.Lp2vs:
	movsd	(%r10), %xmm1
	movsd	(%r8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	%xmm1, %xmm2, %xmm1
	movsd	%xmm1, (%r10)
	addq	$8, %r10
	addq	$8, %r8
	decq	%rsi
	jne	.Lp2vs
.Lp2v1:
	incq	%r11
	cmpq	%r13, %r11
	jl	.Lp2k
	incq	%rbx
	cmpq	%rsi, %rbx
	jl	.Lp2

	# ===== Product 3: G = E * F =====
	# rdi=ni, rsi=nj, rcx=nl, E=r9, F=16(%rsp), G=40(%rsp)
	movq	%rcx, %r12		# r12 = nl
	movq	%rsi, %r13		# r13 = nj
	movq	40(%rsp), %r14		# r14 = G
	movq	%r9, %r15		# r15 = E
	movq	16(%rsp), %r10		# r10 = F
	movq	$0, %rbx

.Lp3:
	# Zero row i of G: nl doubles
	movq	%r12, %rcx
	imulq	%rbx, %rcx
	leaq	(%r14,%rcx,8), %rax		# rax = &G[i][0]
	movq	%r12, %rcx
	andq	$-4, %rcx
	shrq	$2, %rcx
	vpxor	%ymm0, %ymm0, %ymm0
	testq	%rcx, %rcx
	jle	.Lp3z0
	movq	%rax, %r11
.Lp3zv:
	vmovdqu	%ymm0, (%r11)
	addq	$32, %r11
	decq	%rcx
	jne	.Lp3zv
.Lp3z0:
	movq	%r12, %rcx
	andl	$3, %ecx
	testl	%ecx, %ecx
	je	.Lp3z1
	movq	%r12, %r11
	andq	$-4, %r11
	leaq	(%rax,%r11,8), %r11
	movl	%ecx, %esi
.Lp3zs:
	movq	$0, (%r11)
	addq	$8, %r11
	decq	%rsi
	jne	.Lp3zs
.Lp3z1:
	# Row i of E: E + i*nj
	movq	%r13, %rcx
	imulq	%rbx, %rcx
	leaq	(%r15,%rcx,8), %rax		# rax = &E[i][0]
	movq	$0, %r11
.Lp3k:
	movsd	(%rax,%r11,8), %xmm0
	vbroadcastsd	%xmm0, %ymm0
	# Row k of F: F + k*nl
	movq	%r12, %rcx
	imulq	%r11, %rcx
	leaq	(%r10,%rcx,8), %r8		# r8 = &F[k][0]
	movq	%r12, %rcx
	andq	$-4, %rcx
	shrq	$2, %rcx
	testq	%rcx, %rcx
	jle	.Lp3v0
	movq	%r12, %rsi
	imulq	%rbx, %rsi
	leaq	(%r14,%rsi,8), %r14		# r14 = &G[i][0]
.Lp3v:
	vmovupd	(%r8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%r14), %ymm1, %ymm1
	vmovupd	%ymm1, (%r14)
	addq	$32, %r8
	addq	$32, %r14
	decq	%rcx
	jne	.Lp3v
.Lp3v0:
	movq	%r12, %rcx
	andl	$3, %ecx
	testl	%ecx, %ecx
	je	.Lp3v1
	movq	%r12, %r11
	andq	$-4, %r11
	leaq	(%r8,%r11,8), %r8
	movq	%r12, %rsi
	imulq	%rbx, %rsi
	addq	%r11, %rsi
	leaq	(%r14,%rsi,8), %r14
	movl	%ecx, %esi
.Lp3vs:
	movsd	(%r14), %xmm1
	movsd	(%r8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	%xmm1, %xmm2, %xmm1
	movsd	%xmm1, (%r14)
	addq	$8, %r14
	addq	$8, %r8
	decq	%rsi
	jne	.Lp3vs
.Lp3v1:
	incq	%r11
	cmpq	%r13, %r11
	jl	.Lp3k
	incq	%rbx
	cmpq	%rdi, %rbx
	jl	.Lp3

	vzeroupper
	addq	$48, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size mm3, .-mm3
	.section .note.GNU-stack, "", %progbits
