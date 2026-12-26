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
	pushq	%r11
	pushq	%r10
	# Stack layout after 8 pushes (64 bytes):
	# rsp+8:  ni, rsp+16: nj, rsp+24: nk, rsp+32: nl, rsp+40: nm
	# rsp+48: E, rsp+56: A, rsp+64: B, rsp+72: F, rsp+80: C, rsp+88: D, rsp+96: G
	movq	%rdi, 8(%rsp)   # save ni
	movq	%rsi, 16(%rsp)  # save nj
	movq	%rdx, 24(%rsp)  # save nk
	movq	%rcx, 32(%rsp)  # save nl
	movq	%r8, 40(%rsp)   # save nm
	movq	%r9, 48(%rsp)   # save E
	movq	56(%rsp), %rbx  # A
	movq	64(%rsp), %rbp  # B
	movq	72(%rsp), %r12  # F
	movq	80(%rsp), %r13  # C
	movq	88(%rsp), %r14  # D
	movq	96(%rsp), %r15  # G

	# E = A * B
	# A is ni x nk, B is nk x nj, E is ni x nj
	movq	8(%rsp), %rdi   # ni
	movq	16(%rsp), %rsi  # nj
	movq	24(%rsp), %rdx  # nk
	movq	$0, %r11
	cmpq	%rdi, %r11
	jge	.Ld1
.L1:
	# Zero out row of E
	movq	%r11, %rax
	imulq	%rsi, %rax
	shlq	$3, %rax
	lea	(%r9, %rax), %rax
	movq	%rsi, %r10
	# Zero in 16-byte chunks
	jmp	.Lz1
.Lz1:
	cmpq	$2, %r10
	jb	.Lz1s
	vmovapd	%xmm0, (%rax)
	addq	$16, %rax
	subq	$2, %r10
	jmp	.Lz1
.Lz1s:
	cmpq	$1, %r10
	jbe	.Lz1d
	movsd	%xmm0, (%rax)
.Lz1d:
	# Inner loop over k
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
	movq	%rax, %r10       # j vec count
	jmp	.L1v
.L1v:
	vmovupd	(%r14, %r10, 8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%r13, %r10, 8), %ymm1, %ymm1
	vmovupd	%ymm1, (%r13, %r10, 8)
	addq	$4, %r10
	cmpq	%rsi, %r10
	jb	.L1v
	movq	%r10, %rax
.L1s:
	cmpq	%rsi, %rax
	jae	.L1sd
	movsd	(%r14, %rax, 8), %xmm1
	vmulsd	%ymm0, %xmm1, %xmm1
	vmovsd	(%r13, %rax, 8), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%r13, %rax, 8)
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
	# C is nj x nm, D is nm x nl, F is nj x nl
	movq	16(%rsp), %rsi  # nj
	movq	40(%rsp), %r8   # nm
	movq	32(%rsp), %rcx  # nl
	movq	$0, %r11
	cmpq	%rsi, %r11
	jge	.Ld2
.L2:
	# Zero out row of F
	movq	%r11, %rax
	imulq	%rcx, %rax
	shlq	$3, %rax
	lea	(%r12, %rax), %rax
	movq	%rcx, %r10
	jmp	.Lz2
.Lz2:
	cmpq	$2, %r10
	jb	.Lz2s
	vmovapd	%xmm0, (%rax)
	addq	$16, %rax
	subq	$2, %r10
	jmp	.Lz2
.Lz2s:
	cmpq	$1, %r10
	jbe	.Lz2d
	movsd	%xmm0, (%rax)
.Lz2d:
	# Inner loop over k
	movq	$0, %r10
	cmpq	%r8, %r10
	jge	.Ln2
	movq	%r11, %rax
	imulq	%r8, %rax
	shlq	$3, %rax
	lea	(%r13, %rax), %r14  # C row base
	movq	%r11, %rax
	imulq	%rcx, %rax
	shlq	$3, %rax
	lea	(%r12, %rax), %r15  # F row base
.L2k:
	movsd	(%r14, %r10, 8), %xmm0
	vbroadcastsd	%xmm0, %ymm0
	movq	%r10, %rax
	imulq	%rcx, %rax
	shlq	$3, %rax
	lea	(%rbp, %rax), %rbx  # D row base -- wait, D is in r14 originally, but I reused r14 for C row
	# I need to reload D pointer. D was originally in r14, but I overwrote it.
	# Let me reload D from stack
	movq	88(%rsp), %rbx  # D
	movq	%r10, %rax
	imulq	%rcx, %rax
	shlq	$3, %rax
	lea	(%rbx, %rax), %r14  # D row base
	movq	%rcx, %rax
	andq	$-4, %rax
	movq	%rax, %r10       # j vec count
	jmp	.L2v
.L2v:
	vmovupd	(%r14, %r10, 8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%r15, %r10, 8), %ymm1, %ymm1
	vmovupd	%ymm1, (%r15, %r10, 8)
	addq	$4, %r10
	cmpq	%rcx, %r10
	jb	.L2v
	movq	%r10, %rax
.L2s:
	cmpq	%rcx, %rax
	jae	.L2sd
	movsd	(%r14, %rax, 8), %xmm1
	vmulsd	%ymm0, %xmm1, %xmm1
	vmovsd	(%r15, %rax, 8), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%r15, %rax, 8)
	addq	$1, %rax
	jmp	.L2s
.L2sd:
	addq	$1, %r10
	cmpq	%r8, %r10
	jb	.L2k
.Ln2:
	addq	$1, %r11
	cmpq	%rsi, %r11
	jb	.L2
.Ld2:

	# G = E * F
	# E is ni x nj, F is nj x nl, G is ni x nl
	movq	8(%rsp), %rdi   # ni
	movq	16(%rsp), %rsi  # nj
	movq	32(%rsp), %rcx  # nl
	movq	$0, %r11
	cmpq	%rdi, %r11
	jge	.Ld3
.L3:
	# Zero out row of G
	movq	%r11, %rax
	imulq	%rcx, %rax
	shlq	$3, %rax
	lea	(%r15, %rax), %rax
	movq	%rcx, %r10
	jmp	.Lz3
.Lz3:
	cmpq	$2, %r10
	jb	.Lz3s
	vmovapd	%xmm0, (%rax)
	addq	$16, %rax
	subq	$2, %r10
	jmp	.Lz3
.Lz3s:
	cmpq	$1, %r10
	jbe	.Lz3d
	movsd	%xmm0, (%rax)
.Lz3d:
	# Inner loop over k
	movq	$0, %r10
	cmpq	%rsi, %r10
	jge	.Ln3
	movq	%r11, %rax
	imulq	%rsi, %rax
	shlq	$3, %rax
	lea	(%r9, %rax), %r12  # E row base
	movq	%r11, %rax
	imulq	%rcx, %rax
	shlq	$3, %rax
	lea	(%r15, %rax), %r13  # G row base
.L3k:
	movsd	(%r12, %r10, 8), %xmm0
	vbroadcastsd	%xmm0, %ymm0
	movq	%r10, %rax
	imulq	%rcx, %rax
	shlq	$3, %rax
	lea	(%r12, %rax), %r14  # F row base -- wait, F is in r12, but I just used r12 for E row
	# I need to reload F pointer. F was originally in r12, but I overwrote it.
	movq	72(%rsp), %rbx  # F
	movq	%r10, %rax
	imulq	%rcx, %rax
	shlq	$3, %rax
	lea	(%rbx, %rax), %r14  # F row base
	movq	%rcx, %rax
	andq	$-4, %rax
	movq	%rax, %r10       # j vec count
	jmp	.L3v
.L3v:
	vmovupd	(%r14, %r10, 8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%r13, %r10, 8), %ymm1, %ymm1
	vmovupd	%ymm1, (%r13, %r10, 8)
	addq	$4, %r10
	cmpq	%rcx, %r10
	jb	.L3v
	movq	%r10, %rax
.L3s:
	cmpq	%rcx, %rax
	jae	.L3sd
	movsd	(%r14, %rax, 8), %xmm1
	vmulsd	%ymm0, %xmm1, %xmm1
	vmovsd	(%r13, %rax, 8), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%r13, %rax, 8)
	addq	$1, %rax
	jmp	.L3s
.L3sd:
	addq	$1, %r10
	cmpq	%rsi, %r10
	jb	.L3k
.Ln3:
	addq	$1, %r11
	cmpq	%rdi, %r11
	jb	.L3
.Ld3:

	vzeroupper
	popq	%r10
	popq	%r11
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	mm3, .-mm3
	.section	.note.GNU-stack,"",@progbits
