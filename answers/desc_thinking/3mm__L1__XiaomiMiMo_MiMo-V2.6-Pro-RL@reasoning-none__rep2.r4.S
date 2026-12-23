.text
.globl mm3
.type mm3, @function

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# System V AMD64 ABI args:
#   rdi=ni  rsi=nj  rdx=nk  rcx=nl  r8=nm  r9=E
#   stack: A, B, F, C, D, G  (in this order)
#
# Locals (rsp+0 .. rsp+88):
#   0  ni
#   8  nj
#   16 nk
#   24 nl
#   32 nm
#   40 E
#   48 A
#   56 B
#   64 F
#   72 C
#   80 D
#   88 G

mm3:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# 6 pushes: 48 bytes. Then sub 104 = 152 total (152 mod 16 = 8).
	# Entry rsp ≡ 8 (mod 16). After: rsp ≡ (8 - 152) ≡ 0 (mod 16). Aligned.
	subq	$104, %rsp

	movq	%rdi,  0(%rsp)
	movq	%rsi,  8(%rsp)
	movq	%rdx, 16(%rsp)
	movq	%rcx, 24(%rsp)
	movq	%r8,  32(%rsp)
	movq	%r9,  40(%rsp)

	# entry_rsp = current rsp + 152.  Stack args at entry_rsp+8 .. entry_rsp+48.
	movq	160(%rsp), %rax
	movq	%rax, 48(%rsp)		# A
	movq	168(%rsp), %rax
	movq	%rax, 56(%rsp)		# B
	movq	176(%rsp), %rax
	movq	%rax, 64(%rsp)		# F
	movq	184(%rsp), %rax
	movq	%rax, 72(%rsp)		# C
	movq	192(%rsp), %rax
	movq	%rax, 80(%rsp)		# D
	movq	200(%rsp), %rax
	movq	%rax, 88(%rsp)		# G

	# =========================================================
	# PHASE 1: E = A * B    (ni x nk) * (nk x nj) -> ni x nj
	# =========================================================
	movq	0(%rsp), %rbx		# rbx = ni
	xorq	%r8, %r8		# r8  = i

.L1_i:
	cmpq	%rbx, %r8
	jge	.L1_done

	movq	8(%rsp),  %r13		# r13 = nj
	movq	16(%rsp), %r14		# r14 = nk

	# r10 = &A[i][0]
	movq	%r8, %rax
	imulq	%r14, %rax
	movq	48(%rsp), %r10
	leaq	(%r10,%rax,8), %r10

	# r12 = &E[i][0]
	movq	%r8, %rcx
	imulq	%r13, %rcx
	movq	40(%rsp), %rsi
	leaq	(%rsi,%rcx,8), %r12

	# zero E[i][*] (r13 = nj doubles)
	movq	%r13, %rdx
	xorq	%rax, %rax
	vpxor	%ymm0, %ymm0, %ymm0
.L1_zero:
	movq	%rdx, %rcx
	subq	%rax, %rcx
	jle	.L1_zero_done
	cmpq	$4, %rcx
	jl	.L1_zero_tail
	vmovupd	%ymm0, (%r12,%rax,8)
	addq	$4, %rax
	jmp	.L1_zero
.L1_zero_tail:
	cmpq	%rdx, %rax
	jge	.L1_zero_done
	movsd	%xmm0, (%r12,%rax,8)
	incq	%rax
	jmp	.L1_zero_tail
.L1_zero_done:

	xorq	%rdi, %rdi		# rdi = k
.L1_k:
	cmpq	%r14, %rdi
	jge	.L1_i_next

	vbroadcastsd	(%r10,%rdi,8), %ymm15

	# r11 = &B[k][0]
	movq	%rdi, %rax
	imulq	%r13, %rax
	movq	56(%rsp), %r11
	leaq	(%r11,%rax,8), %r11

	xorq	%rdx, %rdx
.L1_j:
	movq	%r13, %rcx
	subq	%rdx, %rcx
	jle	.L1_j_tail
	cmpq	$4, %rcx
	jl	.L1_j_tail
	vmovupd	(%r12,%rdx,8), %ymm1
	vmovupd	(%r11,%rdx,8), %ymm2
	vmulpd	%ymm15, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%r12,%rdx,8)
	addq	$4, %rdx
	jmp	.L1_j
.L1_j_tail:
	cmpq	%r13, %rdx
	jge	.L1_k_next
	movsd	(%r12,%rdx,8), %xmm1
	movsd	(%r11,%rdx,8), %xmm2
	mulsd	%xmm15, %xmm2
	addsd	%xmm2, %xmm1
	movsd	%xmm1, (%r12,%rdx,8)
	incq	%rdx
	jmp	.L1_j_tail
.L1_k_next:
	incq	%rdi
	jmp	.L1_k
.L1_i_next:
	incq	%r8
	jmp	.L1_i
.L1_done:

	# =========================================================
	# PHASE 2: F = C * D    (nj x nm) * (nm x nl) -> nj x nl
	# =========================================================
	movq	8(%rsp), %rbx		# rbx = nj
	xorq	%r8, %r8

.L2_i:
	cmpq	%rbx, %r8
	jge	.L2_done

	movq	32(%rsp), %r13		# r13 = nm
	movq	24(%rsp), %r14		# r14 = nl

	# r10 = &C[i][0]
	movq	%r8, %rax
	imulq	%r13, %rax
	movq	72(%rsp), %r10
	leaq	(%r10,%rax,8), %r10

	# r12 = &F[i][0]
	movq	%r8, %rcx
	imulq	%r14, %rcx
	movq	64(%rsp), %rsi
	leaq	(%rsi,%rcx,8), %r12

	# zero F[i][*] (nl doubles in r14)
	movq	%r14, %rdx
	xorq	%rax, %rax
	vpxor	%ymm0, %ymm0, %ymm0
.L2_zero:
	movq	%rdx, %rcx
	subq	%rax, %rcx
	jle	.L2_zero_done
	cmpq	$4, %rcx
	jl	.L2_zero_tail
	vmovupd	%ymm0, (%r12,%rax,8)
	addq	$4, %rax
	jmp	.L2_zero
.L2_zero_tail:
	cmpq	%rdx, %rax
	jge	.L2_zero_done
	movsd	%xmm0, (%r12,%rax,8)
	incq	%rax
	jmp	.L2_zero_tail
.L2_zero_done:

	xorq	%rdi, %rdi
.L2_k:
	cmpq	%r13, %rdi
	jge	.L2_i_next

	vbroadcastsd	(%r10,%rdi,8), %ymm15

	# r11 = &D[k][0]
	movq	%rdi, %rax
	imulq	%r14, %rax
	movq	80(%rsp), %r11
	leaq	(%r11,%rax,8), %r11

	xorq	%rdx, %rdx
.L2_j:
	movq	%r14, %rcx
	subq	%rdx, %rcx
	jle	.L2_j_tail
	cmpq	$4, %rcx
	jl	.L2_j_tail
	vmovupd	(%r12,%rdx,8), %ymm1
	vmovupd	(%r11,%rdx,8), %ymm2
	vmulpd	%ymm15, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%r12,%rdx,8)
	addq	$4, %rdx
	jmp	.L2_j
.L2_j_tail:
	cmpq	%r14, %rdx
	jge	.L2_k_next
	movsd	(%r12,%rdx,8), %xmm1
	movsd	(%r11,%rdx,8), %xmm2
	mulsd	%xmm15, %xmm2
	addsd	%xmm2, %xmm1
	movsd	%xmm1, (%r12,%rdx,8)
	incq	%rdx
	jmp	.L2_j_tail
.L2_k_next:
	incq	%rdi
	jmp	.L2_k
.L2_i_next:
	incq	%r8
	jmp	.L2_i
.L2_done:

	# =========================================================
	# PHASE 3: G = E * F    (ni x nj) * (nj x nl) -> ni x nl
	# =========================================================
	movq	0(%rsp), %rbx		# rbx = ni
	xorq	%r8, %r8

.L3_i:
	cmpq	%rbx, %r8
	jge	.L3_done

	movq	8(%rsp),  %r13		# r13 = nj
	movq	24(%rsp), %r14		# r14 = nl

	# r10 = &E[i][0]
	movq	%r8, %rax
	imulq	%r13, %rax
	movq	40(%rsp), %r10
	leaq	(%r10,%rax,8), %r10

	# r12 = &G[i][0]
	movq	%r8, %rcx
	imulq	%r14, %rcx
	movq	88(%rsp), %rsi
	leaq	(%rsi,%rcx,8), %r12

	# zero G[i][*] (nl doubles in r14)
	movq	%r14, %rdx
	xorq	%rax, %rax
	vpxor	%ymm0, %ymm0, %ymm0
.L3_zero:
	movq	%rdx, %rcx
	subq	%rax, %rcx
	jle	.L3_zero_done
	cmpq	$4, %rcx
	jl	.L3_zero_tail
	vmovupd	%ymm0, (%r12,%rax,8)
	addq	$4, %rax
	jmp	.L3_zero
.L3_zero_tail:
	cmpq	%rdx, %rax
	jge	.L3_zero_done
	movsd	%xmm0, (%r12,%rax,8)
	incq	%rax
	jmp	.L3_zero_tail
.L3_zero_done:

	xorq	%rdi, %rdi
.L3_k:
	cmpq	%r13, %rdi
	jge	.L3_i_next

	vbroadcastsd	(%r10,%rdi,8), %ymm15

	# r11 = &F[k][0]
	movq	%rdi, %rax
	imulq	%r14, %rax
	movq	64(%rsp), %r11
	leaq	(%r11,%rax,8), %r11

	xorq	%rdx, %rdx
.L3_j:
	movq	%r14, %rcx
	subq	%rdx, %rcx
	jle	.L3_j_tail
	cmpq	$4, %rcx
	jl	.L3_j_tail
	vmovupd	(%r12,%rdx,8), %ymm1
	vmovupd	(%r11,%rdx,8), %ymm2
	vmulpd	%ymm15, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%r12,%rdx,8)
	addq	$4, %rdx
	jmp	.L3_j
.L3_j_tail:
	cmpq	%r14, %rdx
	jge	.L3_k_next
	movsd	(%r12,%rdx,8), %xmm1
	movsd	(%r11,%rdx,8), %xmm2
	mulsd	%xmm15, %xmm2
	addsd	%xmm2, %xmm1
	movsd	%xmm1, (%r12,%rdx,8)
	incq	%rdx
	jmp	.L3_j_tail
.L3_k_next:
	incq	%rdi
	jmp	.L3_k
.L3_i_next:
	incq	%r8
	jmp	.L3_i
.L3_done:

	addq	$104, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

.size	mm3, .-mm3
