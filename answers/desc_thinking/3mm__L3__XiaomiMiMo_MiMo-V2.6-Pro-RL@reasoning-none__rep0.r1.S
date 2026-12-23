	.text
	.globl mm3
	.p2align 4,,15
	.type mm3, @function
mm3:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$128, %rsp

	movq	%rdi, -48(%rbp)		# ni
	movq	%rsi, -56(%rbp)		# nj
	movq	%rdx, -64(%rbp)		# nk
	movq	%rcx, -72(%rbp)		# nl
	movq	%r8,  -80(%rbp)		# nm
	movq	%r9,  -88(%rbp)		# E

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

	# -----------------------------------------------------------------
	# Phase 1:  E = A * B        (ni x nk) * (nk x nj) -> (ni x nj)
	# -----------------------------------------------------------------
	movq	-48(%rbp), %r12		# row count = ni
	movq	-56(%rbp), %r13		# col count = nj
	movq	-64(%rbp), %r14		# inner dim = nk
	movq	-88(%rbp), %r15		# E row ptr (walks rows)
	movq	-96(%rbp), %rbx		# A row ptr (walks rows)
	movq	-104(%rbp), %r10	# B base
	movq	%r13, %rdx
	andq	$-4, %rdx		# rdx = nj & ~3

	xorq	%rsi, %rsi		# i = 0
.Li1:
	cmpq	%rsi, %r12
	jge	.Ldone1

	vxorpd	%ymm1, %ymm1, %ymm1
	movq	%r15, %rdi		# rdi = E row
	xorq	%rax, %rax
.Lzero1:
	cmpq	%rax, %rdx
	jle	.Lzero1s
	vmovupd	%ymm1, (%rdi, %rax, 8)
	addq	$4, %rax
	jmp	.Lzero1
.Lzero1s:
	cmpq	%rax, %r13
	jle	.Lzero1_done
.Lzero1s_loop:
	vmovsd	%xmm1, (%rdi, %rax, 8)
	incq	%rax
	cmpq	%rax, %r13
	jg	.Lzero1s_loop
.Lzero1_done:

	movq	%rbx, %r9		# r9  = &A[i,0]
	movq	%r10, %r11		# r11 = &B[0,0]
	movq	%r14, %rcx		# k counter
.Lk1:
	testq	%rcx, %rcx
	jz	.Ldone_k1
	vbroadcastsd (%r9), %ymm0	# ymm0 = A[i,k] broadcast
	xorq	%rax, %rax
.Lj1v:
	cmpq	%rax, %rdx
	jle	.Lj1s
	vmovupd	(%r11, %rax, 8), %ymm2
	vmulpd	%ymm2, %ymm0, %ymm2
	vmovupd	(%rdi, %rax, 8), %ymm3
	vaddpd	%ymm3, %ymm2, %ymm3
	vmovupd	%ymm3, (%rdi, %rax, 8)
	addq	$4, %rax
	jmp	.Lj1v
.Lj1s:
	cmpq	%rax, %r13
	jle	.Lk1_next
	vmovsd	(%r11, %rax, 8), %xmm2
	vmulsd	%xmm2, %xmm0, %xmm2
	vmovsd	(%rdi, %rax, 8), %xmm3
	vaddsd	%xmm3, %xmm2, %xmm3
	vmovsd	%xmm3, (%rdi, %rax, 8)
	incq	%rax
	jmp	.Lj1s
.Lk1_next:
	addq	$8, %r9			# next A element
	leaq	(%r11, %r13, 8), %r11	# next B row
	decq	%rcx
	jmp	.Lk1
.Ldone_k1:
	leaq	(%r15, %r13, 8), %r15	# next E row
	leaq	(%rbx, %r14, 8), %rbx	# next A row
	incq	%rsi
	jmp	.Li1
.Ldone1:

	# -----------------------------------------------------------------
	# Phase 2:  F = C * D        (nj x nm) * (nm x nl) -> (nj x nl)
	# -----------------------------------------------------------------
	movq	-56(%rbp), %r12		# row count = nj
	movq	-72(%rbp), %r13		# col count = nl
	movq	-80(%rbp), %r14		# inner dim = nm
	movq	-112(%rbp), %r15	# F row ptr (walks rows)
	movq	-120(%rbp), %rbx	# C row ptr (walks rows)
	movq	-128(%rbp), %r10	# D base
	movq	%r13, %rdx
	andq	$-4, %rdx		# rdx = nl & ~3

	xorq	%rsi, %rsi		# j = 0
.Li2:
	cmpq	%rsi, %r12
	jge	.Ldone2

	vxorpd	%ymm1, %ymm1, %ymm1
	movq	%r15, %rdi
	xorq	%rax, %rax
.Lzero2:
	cmpq	%rax, %rdx
	jle	.Lzero2s
	vmovupd	%ymm1, (%rdi, %rax, 8)
	addq	$4, %rax
	jmp	.Lzero2
.Lzero2s:
	cmpq	%rax, %r13
	jle	.Lzero2_done
.Lzero2s_loop:
	vmovsd	%xmm1, (%rdi, %rax, 8)
	incq	%rax
	cmpq	%rax, %r13
	jg	.Lzero2s_loop
.Lzero2_done:

	movq	%rbx, %r9		# r9  = &C[j,0]
	movq	%r10, %r11		# r11 = &D[0,0]
	movq	%r14, %rcx		# m counter
.Lk2:
	testq	%rcx, %rcx
	jz	.Ldone_k2
	vbroadcastsd (%r9), %ymm0	# ymm0 = C[j,m] broadcast
	xorq	%rax, %rax
.Ll2v:
	cmpq	%rax, %rdx
	jle	.Ll2s
	vmovupd	(%r11, %rax, 8), %ymm2
	vmulpd	%ymm2, %ymm0, %ymm2
	vmovupd	(%rdi, %rax, 8), %ymm3
	vaddpd	%ymm3, %ymm2, %ymm3
	vmovupd	%ymm3, (%rdi, %rax, 8)
	addq	$4, %rax
	jmp	.Ll2v
.Ll2s:
	cmpq	%rax, %r13
	jle	.Lk2_next
	vmovsd	(%r11, %rax, 8), %xmm2
	vmulsd	%xmm2, %xmm0, %xmm2
	vmovsd	(%rdi, %rax, 8), %xmm3
	vaddsd	%xmm3, %xmm2, %xmm3
	vmovsd	%xmm3, (%rdi, %rax, 8)
	incq	%rax
	jmp	.Ll2s
.Lk2_next:
	addq	$8, %r9
	leaq	(%r11, %r13, 8), %r11
	decq	%rcx
	jmp	.Lk2
.Ldone_k2:
	leaq	(%r15, %r13, 8), %r15
	leaq	(%rbx, %r14, 8), %rbx
	incq	%rsi
	jmp	.Li2
.Ldone2:

	# -----------------------------------------------------------------
	# Phase 3:  G = E * F        (ni x nj) * (nj x nl) -> (ni x nl)
	# -----------------------------------------------------------------
	movq	-48(%rbp), %r12		# row count = ni
	movq	-72(%rbp), %r13		# col count = nl
	movq	-56(%rbp), %r14		# inner dim = nj
	movq	-136(%rbp), %r15	# G row ptr (walks rows)
	movq	-88(%rbp), %rbx		# E row ptr (walks rows)
	movq	-112(%rbp), %r10	# F base
	movq	%r13, %rdx
	andq	$-4, %rdx		# rdx = nl & ~3

	xorq	%rsi, %rsi		# i = 0
.Li3:
	cmpq	%rsi, %r12
	jge	.Ldone3

	vxorpd	%ymm1, %ymm1, %ymm1
	movq	%r15, %rdi
	xorq	%rax, %rax
.Lzero3:
	cmpq	%rax, %rdx
	jle	.Lzero3s
	vmovupd	%ymm1, (%rdi, %rax, 8)
	addq	$4, %rax
	jmp	.Lzero3
.Lzero3s:
	cmpq	%rax, %r13
	jle	.Lzero3_done
.Lzero3s_loop:
	vmovsd	%xmm1, (%rdi, %rax, 8)
	incq	%rax
	cmpq	%rax, %r13
	jg	.Lzero3s_loop
.Lzero3_done:

	movq	%rbx, %r9		# r9  = &E[i,0]
	movq	%r10, %r11		# r11 = &F[0,0]
	movq	%r14, %rcx		# j counter
.Lk3:
	testq	%rcx, %rcx
	jz	.Ldone_k3
	vbroadcastsd (%r9), %ymm0	# ymm0 = E[i,j] broadcast
	xorq	%rax, %rax
.Ll3v:
	cmpq	%rax, %rdx
	jle	.Ll3s
	vmovupd	(%r11, %rax, 8), %ymm2
	vmulpd	%ymm2, %ymm0, %ymm2
	vmovupd	(%rdi, %rax, 8), %ymm3
	vaddpd	%ymm3, %ymm2, %ymm3
	vmovupd	%ymm3, (%rdi, %rax, 8)
	addq	$4, %rax
	jmp	.Ll3v
.Ll3s:
	cmpq	%rax, %r13
	jle	.Lk3_next
	vmovsd	(%r11, %rax, 8), %xmm2
	vmulsd	%xmm2, %xmm0, %xmm2
	vmovsd	(%rdi, %rax, 8), %xmm3
	vaddsd	%xmm3, %xmm2, %xmm3
	vmovsd	%xmm3, (%rdi, %rax, 8)
	incq	%rax
	jmp	.Ll3s
.Lk3_next:
	addq	$8, %r9
	leaq	(%r11, %r13, 8), %r11
	decq	%rcx
	jmp	.Lk3
.Ldone_k3:
	leaq	(%r15, %r13, 8), %r15
	leaq	(%rbx, %r14, 8), %rbx
	incq	%rsi
	jmp	.Li3
.Ldone3:

	addq	$128, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size mm3, .-mm3
