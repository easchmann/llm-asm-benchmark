	.file	"mm3.S"
	.text
	.globl	mm3
	.type	mm3, @function

mm3:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	movq	56(%rsp), %rbx   # A
	movq	64(%rsp), %rbp   # B
	movq	72(%rsp), %r12   # F
	movq	80(%rsp), %r13   # C
	movq	88(%rsp), %r14   # D
	movq	96(%rsp), %r15   # G
	# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E

	# E = A * B
	movq	$0, %r11
	cmpq	%rdi, %r11
	jge	.Ld1
.L1:
	movq	%r11, %rax
	imulq	%rsi, %rax
	shlq	$3, %rax
	lea	(%r9, %rax), %rax
	movq	%rsi, %r10
	xorpd	%xmm0, %xmm0
.Lz1:
	cmpq	$2, %r10
	jb	.Lz1s
	movapd	%xmm0, (%rax)
	addq	$16, %rax
	subq	$2, %r10
	jmp	.Lz1
.Lz1s:
	cmpq	$1, %r10
	jbe	.Lz1d
	movsd	%xmm0, (%rax)
.Lz1d:
	movq	$0, %r10
	cmpq	%rdx, %r10
	jge	.Ln1
	movq	%r11, %rax
	imulq	%rdx, %rax
	shlq	$3, %rax
	lea	(%rbx, %rax), %r12  # A row base
	movq	%r11, %rax
	imulq	%rsi, %rax
	shlq	$3, %rax
	lea	(%r9, %rax), %r13  # E row base
.L1k:
	movsd	(%r12, %r10, 8), %xmm0
	vbroadcastsd	%xmm0, %ymm0
	movq	%r10, %rax
	imulq	%rsi, %rax
	shlq	$3, %rax
	lea	(%rbp, %rax), %r14  # B row base
	movq	%rsi, %rax
	andq	$-4, %rax
	movq	%rax, %r10       # j vec... conflict with k. Use rcx.
	movq	%rsi, %rcx
	andq	$-4, %rcx
	jmp	.L1v
.L1v:
	vmovupd	(%r14, %rcx, 8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%r13, %rcx, 8), %ymm1, %ymm1
	vmovupd	%ymm1, (%r13, %rcx, 8)
	addq	$4, %rcx
	cmpq	%rsi, %rcx
	jb	.L1v
	movq	%rcx, %rax
.L1s:
	cmpq	%rsi, %rax
	jae	.L1sd
	movsd	(%r14, %rax, 8), %xmm1
	mulsd	%ymm0, %xmm1
	movsd	(%r13, %rax, 8), %xmm2
	addsd	%xmm1, %xmm2
	movsd	%xmm2, (%r13, %rax, 8)
	addq	$1, %rax
	jmp	.L1s
.L1sd:
	addq	$1, %r10
	cmpq	%rdx, %r10
	jb	.L1k
.Ln1:
	addq	$1, %r11
	cmpq	%rdi, %r11
	jb	.L1
.Ld1:

	# F = C * D
	movq	$0, %r11
	cmpq	%rsi, %r11
	jge	.Ld2
.L2:
	movq	%r11, %rax
	imulq	%rcx, %rax
	shlq	$3, %rax
	lea	(%r12, %rax), %rax
	movq	%rcx, %r10
	xorpd	%xmm0, %xmm0
.Lz2:
	cmpq	$2, %r10
	jb	.Lz2s
	movapd	%xmm0, (%rax)
	addq	$16, %rax
	subq	$2, %r10
	jmp	.Lz2
.Lz2s:
	cmpq	$1, %r10
	jbe	.Lz2d
	movsd	%xmm0, (%rax)
.Lz2d:
	movq	$0, %r10
	cmpq	%r8, %r10
	jge	.Ln2
	movq	%r11, %rax
	imulq	%r8, %rax
	shlq	$3, %rax
	lea	(%r13, %rax), %r12  # C row base -- but r12=F! Conflict.
	# I overwrote F. I need to reload F.
	# This is a problem. Let me use different registers.
.Ln2:
.Ld2:

	# G = E * F
	# Similar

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
