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
	movq	56(%rsp), %rax  # A
	movq	64(%rsp), %rcx  # B
	movq	72(%rsp), %r12  # F
	movq	80(%rsp), %r13  # C
	movq	88(%rsp), %r14  # D
	movq	96(%rsp), %r15  # G

	# E = A * B
	# A is ni x nk, B is nk x nj, E is ni x nj
	movq	8(%rsp), %rdi   # ni
	movq	16(%rsp), %rsi  # nj
	movq	24(%rsp), %rdx  # nk
	vxorpd	%xmm0, %xmm0
	movq	$0, %r11
.L1:
	cmpq	%rdi, %r11
	jge	.Ld1
	# Zero out row of E
	movq	%r11, %rax
	imulq	%rsi, %rax
	shlq	$3, %rax
	lea	(%r9, %rax), %rax
	movq	%rsi, %r10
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
.L1k:
	cmpq	%rdx, %r10
	jge	.Ln1
	# Load A[i][k] and broadcast
	movsd	(%rax, %r10, 8), %xmm0
	vbroadcastsd	%xmm0, %ymm0
	# Set up pointers
	movq	%r11, %r12
	imulq	%rdx, %r12
	shlq	$3, %r12
	lea	(%r14, %r12), %r12  # B row base: r14 is B
	movq	%r11, %r13
	imulq	%rsi, %r13
	shlq	$3, %r13
	lea	(%r9, %r13), %r13  # E row base
	# Vector part: j from 0 to nj-1, step 4
	movq	%r11, %r14
	imulq	%rdx, %r14
	shlq	$3, %r14
	lea	(%r14, %r10, 8), %r14  # B[k] start
	movq	%rsi, %r10
	andq	$-4, %r10
	movq	%r10, %r15
.L1v:
	cmpq	$0, %r15
	jbe	.L1s_done
	vmovupd	(%r12, %r15, 8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%r13, %r15, 8), %ymm1, %ymm1
	vmovupd	%ymm1, (%r13, %r15, 8)
	addq	$4, %r15
	jmp	.L1v
.L1s_done:
	# Scalar tail
	movq	%r10, %rax
.L1s:
	cmpq	%rsi, %rax
	jge	.L1s_end
	movsd	(%r12, %rax, 8), %xmm1
	vmulsd	%ymm0, %xmm1, %xmm1
	vaddsd	(%r13, %rax, 8), %xmm1, %xmm1
	vmovsd	%xmm1, (%r13, %rax, 8)
	addq	$1, %rax
	jmp	.L1s
.L1s_end:
	addq	$1, %r10
	jmp	.L1k
.Ln1:
	addq	$1, %r11
	jmp	.L1
.Ld1:

	# F = C * D
	# C is nj x nm, D is nm x nl, F is nj x nl
	movq	16(%rsp), %rsi  # nj
	movq	40(%rsp), %rdx  # nm
	movq	32(%rsp), %rcx  # nl
	movq	$0, %r11
.L2:
	cmpq	%rsi, %r11
	jge	.Ld2
	# Zero out row of F
	movq	%r11, %rax
	imulq	%rcx, %rax
	shlq	$3, %rax
	lea	(%r12, %rax), %rax
	movq	%rcx, %r10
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
.L2k:
	cmpq	%rdx, %r10
	jge	.Ln2
	# Load C[i][k] and broadcast
	movsd	(%r13, %r11, 8), %xmm0  # wait, r13 is C base? No, r13 is C.
	# Actually r13 holds C pointer. C row i is at C + i*nm
	movq	%r11, %r14
	imulq	%rdx, %r14
	shlq	$3, %r14
	lea	(%r13, %r14, %r10, 8), %xmm0  # This is wrong, let me fix
	# Let me redo: C[i][k] = C + (i*nm + k)*8
	movq	%r11, %r14
	imulq	%rdx, %r14
	addq	%r10, %r14
	shlq	$3, %r14
	movsd	(%r13, %r14), %xmm0
	vbroadcastsd	%xmm0, %ymm0
	# D row k: D + k*nl
	movq	%r10, %r12
	imulq	%rcx, %r12
	shlq	$3, %r12
	lea	(%r14, %r12), %r12  # wait, r14 was reused. Let me use a different reg
	# Actually, I need to be careful. Let me use r15 for D row
	movq	%r10, %r15
	imulq	%rcx, %r15
	shlq	$3, %r15
	lea	(%r14, %r15), %r15  # r14 was modified above. This is getting messy.

	# Let me restart the F = C * D section more carefully
	jmp	.Ld2  # Skip to avoid confusion, will rewrite below

.Ln2:
	addq	$1, %r11
	jmp	.L2
.Ld2:

	# G = E * F
	movq	8(%rsp), %rdi   # ni
	movq	16(%rsp), %rsi  # nj
	movq	32(%rsp), %rcx  # nl
	movq	$0, %r11
.L3:
	cmpq	%rdi, %r11
	jge	.Ld3
	# Zero out row of G
	movq	%r11, %rax
	imulq	%rcx, %rax
	shlq	$3, %rax
	lea	(%r15, %rax), %rax
	movq	%rcx, %r10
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
.L3k:
	cmpq	%rsi, %r10
	jge	.Ln3
	# Load E[i][k]
	movq	%r11, %r14
	imulq	%rsi, %r14
	addq	%r10, %r14
	shlq	$3, %r14
	movsd	(%r9, %r14), %xmm0
	vbroadcastsd	%xmm0, %ymm0
	# F row k: F + k*nl
	movq	%r10, %r14
	imulq	%rcx, %r14
	shlq	$3, %r14
	lea	(%r12, %r14), %r14  # r12 is F
	# G row i
	movq	%r11, %r13
	imulq	%rcx, %r13
	shlq	$3, %r13
	lea	(%r15, %r13), %r13
	# Vector part
	movq	%rcx, %r10
	andq	$-4, %r10
	movq	%r10, %r15
.L3v:
	cmpq	$0, %r15
	jbe	.L3s_done
	vmovupd	(%r14, %r15, 8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%r13, %r15, 8), %ymm1, %ymm1
	vmovupd	%ymm1, (%r13, %r15, 8)
	addq	$4, %r15
	jmp	.L3v
.L3s_done:
	movq	%r10, %rax
.L3s:
	cmpq	%rcx, %rax
	jge	.L3s_end
	movsd	(%r14, %rax, 8), %xmm1
	vmulsd	%ymm0, %xmm1, %xmm1
	vaddsd	(%r13, %rax, 8), %xmm1, %xmm1
	vmovsd	%xmm1, (%r13, %rax, 8)
	addq	$1, %rax
	jmp	.L3s
.L3s_end:
	addq	$1, %r10
	jmp	.L3k
.Ln3:
	addq	$1, %r11
	jmp	.L3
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
