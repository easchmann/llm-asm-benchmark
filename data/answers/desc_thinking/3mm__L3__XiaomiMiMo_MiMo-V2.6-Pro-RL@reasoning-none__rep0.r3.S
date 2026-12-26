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
	subq	$96, %rsp

	# Save all arguments to stack (stack args at 16(%rbp)..56(%rbp))
	movq	%rdi, 0(%rsp)      # ni
	movq	%rsi, 8(%rsp)      # nj
	movq	%rdx, 16(%rsp)     # nk
	movq	%rcx, 24(%rsp)     # nl
	movq	%r8,  32(%rsp)     # nm
	movq	%r9,  40(%rsp)     # E
	movq	16(%rbp), %rax
	movq	%rax, 48(%rsp)     # A
	movq	24(%rbp), %rax
	movq	%rax, 56(%rsp)     # B
	movq	32(%rbp), %rax
	movq	%rax, 64(%rsp)     # F
	movq	40(%rbp), %rax
	movq	%rax, 72(%rsp)     # C
	movq	48(%rbp), %rax
	movq	%rax, 80(%rsp)     # D
	movq	56(%rbp), %rax
	movq	%rax, 88(%rsp)     # G

	# ============================================================
	# Phase 1: E = A * B (ni x nj = ni x nk * nk x nj)
	# ============================================================
	movq	0(%rsp), %r12      # ni
	movq	8(%rsp), %r13      # nj
	movq	16(%rsp), %r14     # nk
	movq	%r13, %r15
	andq	$-4, %r15          # nj & ~3 (vector part)

	xorl	%esi, %esi         # i = 0
.Li1:
	cmpq	%r12, %rsi
	jae	.Le1done

	# Compute E[i] row address
	movq	%rsi, %rax
	imulq	%r13, %rax
	leaq	(,%rax,8), %rbx
	movq	40(%rsp), %rdi
	addq	%rbx, %rdi          # rdi = &E[i][0]

	# Zero E[i][0..nj-1]
	vxorpd	%xmm1, %xmm1, %xmm1
	xorl	%eax, %eax
.Lz1:
	cmpq	%r15, %rax
	jae	.Lz1s
	vmovupd	%ymm1, (%rdi,%rax,8)
	addq	$4, %rax
	jmp	.Lz1
.Lz1s:
	cmpq	%r13, %rax
	jae	.Lz1done
	vmovsd	%xmm1, (%rdi,%rax,8)
	incq	%rax
	jmp	.Lz1s
.Lz1done:

	movq	48(%rsp), %r10     # A base
	movq	56(%rsp), %r11     # B base
	movq	%rsi, %rax
	imulq	%r14, %rax
	leaq	(%r10,%rax,8), %r9  # r9 = &A[i][0]

	xorl	%eax, %eax          # k = 0
.Lk1:
	cmpq	%r14, %rax
	jae	.Le1done_k

	vbroadcastsd (%r9), %ymm0
	addq	$8, %r9

	movq	%rax, %r8
	imulq	%r13, %r8
	leaq	(%r11,%r8,8), %r8  # r8 = &B[k][0]

	xorl	%ebx, %ebx          # j = 0
.Lj1v:
	cmpq	%r15, %rbx
	jae	.Lj1s
	vmovupd	(%r8,%rbx,8), %ymm2
	vmulpd	%ymm2, %ymm0, %ymm2
	vmovupd	(%rdi,%rbx,8), %ymm3
	vaddpd	%ymm3, %ymm2, %ymm3
	vmovupd	%ymm3, (%rdi,%rbx,8)
	addq	$4, %rbx
	jmp	.Lj1v
.Lj1s:
	cmpq	%r13, %rbx
	jae	.Lk1_next
	vmovsd	(%r8,%rbx,8), %xmm2
	vmulsd	%xmm2, %xmm0, %xmm2
	vmovsd	(%rdi,%rbx,8), %xmm3
	vaddsd	%xmm3, %xmm2, %xmm3
	vmovsd	%xmm3, (%rdi,%rbx,8)
	incq	%rbx
	jmp	.Lj1s
.Lk1_next:
	incq	%rax
	jmp	.Lk1
.Le1done_k:
	incq	%rsi
	jmp	.Li1
.Le1done:

	# ============================================================
	# Phase 2: F = C * D (nj x nl = nj x nm * nm x nl)
	# ============================================================
	movq	8(%rsp), %r12      # nj
	movq	24(%rsp), %r13     # nl
	movq	32(%rsp), %r14     # nm
	movq	%r13, %r15
	andq	$-4, %r15          # nl & ~3

	xorl	%esi, %esi         # j = 0
.Li2:
	cmpq	%r12, %rsi
	jae	.Le2done

	movq	%rsi, %rax
	imulq	%r13, %rax
	leaq	(,%rax,8), %rbx
	movq	64(%rsp), %rdi
	addq	%rbx, %rdi          # rdi = &F[j][0]

	vxorpd	%xmm1, %xmm1, %xmm1
	xorl	%eax, %eax
.Lz2:
	cmpq	%r15, %rax
	jae	.Lz2s
	vmovupd	%ymm1, (%rdi,%rax,8)
	addq	$4, %rax
	jmp	.Lz2
.Lz2s:
	cmpq	%r13, %rax
	jae	.Lz2done
	vmovsd	%xmm1, (%rdi,%rax,8)
	incq	%rax
	jmp	.Lz2s
.Lz2done:

	movq	72(%rsp), %r10     # C base
	movq	80(%rsp), %r11     # D base
	movq	%rsi, %rax
	imulq	%r14, %rax
	leaq	(%r10,%rax,8), %r9  # r9 = &C[j][0]

	xorl	%eax, %eax          # m = 0
.Lk2:
	cmpq	%r14, %rax
	jae	.Le2done_k

	vbroadcastsd (%r9), %ymm0
	addq	$8, %r9

	movq	%rax, %r8
	imulq	%r13, %r8
	leaq	(%r11,%r8,8), %r8  # r8 = &D[m][0]

	xorl	%ebx, %ebx          # l = 0
.Ll2v:
	cmpq	%r15, %rbx
	jae	.Ll2s
	vmovupd	(%r8,%rbx,8), %ymm2
	vmulpd	%ymm2, %ymm0, %ymm2
	vmovupd	(%rdi,%rbx,8), %ymm3
	vaddpd	%ymm3, %ymm2, %ymm3
	vmovupd	%ymm3, (%rdi,%rbx,8)
	addq	$4, %rbx
	jmp	.Ll2v
.Ll2s:
	cmpq	%r13, %rbx
	jae	.Lk2_next
	vmovsd	(%r8,%rbx,8), %xmm2
	vmulsd	%xmm2, %xmm0, %xmm2
	vmovsd	(%rdi,%rbx,8), %xmm3
	vaddsd	%xmm3, %xmm2, %xmm3
	vmovsd	%xmm3, (%rdi,%rbx,8)
	incq	%rbx
	jmp	.Ll2s
.Lk2_next:
	incq	%rax
	jmp	.Lk2
.Le2done_k:
	incq	%rsi
	jmp	.Li2
.Le2done:

	# ============================================================
	# Phase 3: G = E * F (ni x nl = ni x nj * nj x nl)
	# ============================================================
	movq	0(%rsp), %r12      # ni
	movq	24(%rsp), %r13     # nl
	movq	8(%rsp), %r14      # nj
	movq	%r13, %r15
	andq	$-4, %r15          # nl & ~3

	xorl	%esi, %esi         # i = 0
.Li3:
	cmpq	%r12, %rsi
	jae	.Le3done

	movq	%rsi, %rax
	imulq	%r13, %rax
	leaq	(,%rax,8), %rbx
	movq	88(%rsp), %rdi
	addq	%rbx, %rdi          # rdi = &G[i][0]

	vxorpd	%xmm1, %xmm1, %xmm1
	xorl	%eax, %eax
.Lz3:
	cmpq	%r15, %rax
	jae	.Lz3s
	vmovupd	%ymm1, (%rdi,%rax,8)
	addq	$4, %rax
	jmp	.Lz3
.Lz3s:
	cmpq	%r13, %rax
	jae	.Lz3done
	vmovsd	%xmm1, (%rdi,%rax,8)
	incq	%rax
	jmp	.Lz3s
.Lz3done:

	movq	40(%rsp), %r10     # E base
	movq	64(%rsp), %r11     # F base
	movq	%rsi, %rax
	imulq	%r14, %rax
	leaq	(%r10,%rax,8), %r9  # r9 = &E[i][0]

	xorl	%eax, %eax          # j = 0
.Lk3:
	cmpq	%r14, %rax
	jae	.Le3done_k

	vbroadcastsd (%r9), %ymm0
	addq	$8, %r9

	movq	%rax, %r8
	imulq	%r13, %r8
	leaq	(%r11,%r8,8), %r8  # r8 = &F[j][0]

	xorl	%ebx, %ebx          # l = 0
.Ll3v:
	cmpq	%r15, %rbx
	jae	.Ll3s
	vmovupd	(%r8,%rbx,8), %ymm2
	vmulpd	%ymm2, %ymm0, %ymm2
	vmovupd	(%rdi,%rbx,8), %ymm3
	vaddpd	%ymm3, %ymm2, %ymm3
	vmovupd	%ymm3, (%rdi,%rbx,8)
	addq	$4, %rbx
	jmp	.Ll3v
.Ll3s:
	cmpq	%r13, %rbx
	jae	.Lk3_next
	vmovsd	(%r8,%rbx,8), %xmm2
	vmulsd	%xmm2, %xmm0, %xmm2
	vmovsd	(%rdi,%rbx,8), %xmm3
	vaddsd	%xmm3, %xmm2, %xmm3
	vmovsd	%xmm3, (%rdi,%rbx,8)
	incq	%rbx
	jmp	.Ll3s
.Lk3_next:
	incq	%rax
	jmp	.Lk3
.Le3done_k:
	incq	%rsi
	jmp	.Li3
.Le3done:

	addq	$96, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size mm3, .-mm3
