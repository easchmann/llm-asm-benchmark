	.text
	.globl mm3
	.type mm3, @function
	.code64

mm3:
	# System V AMD64 ABI:
	# %rdi = ni
	# %rsi = nj
	# %rdx = nk
	# %rcx = nl
	# %r8  = nm
	# %r9  = E
	# Stack: [rsp+16]=A, [rsp+24]=B, [rsp+32]=F, [rsp+40]=C, [rsp+48]=D, [rsp+56]=G

	# Save callee-saved registers
	pushq	%rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx
	# RSP is now orig - 48
	# Stack args: A=[rsp+64], B=[rsp+72], F=[rsp+80], C=[rsp+88], D=[rsp+96], G=[rsp+104]

	# Load all arguments into registers
	movq	%rdi, %r15		# r15 = ni
	movq	%rsi, %rbx		# rbx = nj
	movq	%rdx, %r12		# r12 = nk
	movq	%rcx, %r13		# r13 = nl
	movq	%r8,  %r14		# r14 = nm
	movq	%r9,  %r10		# r10 = E
	movq	64(%rsp), %r11	# r11 = A
	movq	72(%rsp), %r9	# r9  = B
	movq	80(%rsp), %rax	# rax = F
	movq	88(%rsp), %rcx	# rcx = C
	movq	96(%rsp), %r8	# r8  = D
	movq	104(%rsp), %rdx	# rdx = G

	# Phase 1: E = A * B
	# E[i,j] = sum_{k=0}^{nk-1} A[i*nk+k] * B[k*nj+j]
	movq	$0, %rsi		# i
.Lp1_i:
	cmpq	%r15, %rsi
	jge	.Lp1_done
	movq	$0, %rcx		# j
.Lp1_j:
	cmpq	%rbx, %rcx
	jge	.Lp1_next_i
	pxor	%xmm0, %xmm0
	movq	$0, %rdx		# k
.Lp1_k:
	cmpq	%r12, %rdx
	jge	.Lp1_end_k
	# A[i*nk + k]
	movq	%rsi, %rax
	imulq	%r12, %rax
	addq	%rdx, %rax
	shlq	$3, %rax
	addq	%r11, %rax
	movsd	(%rax), %xmm1
	# B[k*nj + j]
	movq	%rdx, %rax
	imulq	%rbx, %rax
	addq	%rcx, %rax
	shlq	$3, %rax
	addq	%r9, %rax
	movsd	(%rax), %xmm2
	mulpd	%xmm2, %xmm1
	addpd	%xmm1, %xmm0
	incq	%rdx
	jmp	.Lp1_k
.Lp1_end_k:
	# Store E[i*nj + j]
	movq	%rsi, %rax
	imulq	%rbx, %rax
	addq	%rcx, %rax
	shlq	$3, %rax
	addq	%r10, %rax
	movsd	%xmm0, (%rax)
	incq	%rcx
	jmp	.Lp1_j
.Lp1_next_i:
	incq	%rsi
	jmp	.Lp1_i
.Lp1_done:

	# Phase 2: F = C * D
	# F[i,j] = sum_{k=0}^{nm-1} C[i*nm+k] * D[k*nl+j]
	movq	$0, %rsi		# i (over nj)
.Lp2_i:
	cmpq	%rbx, %rsi
	jge	.Lp2_done
	movq	$0, %rcx		# j (over nl)
.Lp2_j:
	cmpq	%r13, %rcx
	jge	.Lp2_next_i
	pxor	%xmm0, %xmm0
	movq	$0, %rdx		# k (over nm)
.Lp2_k:
	cmpq	%r14, %rdx
	jge	.Lp2_end_k
	# C[i*nm + k]
	movq	%rsi, %rax
	imulq	%r14, %rax
	addq	%rdx, %rax
	shlq	$3, %rax
	addq	%rcx, %rax	# Wait, rcx is j, but I need C pointer. Bug!
.Lp2_fix:
	# I'll use rax for index computation, and I need C and D base addresses.
	# Let me load C and D into r11 and r8 (overwriting A and D's previous uses, which is fine).
	movq	88(%rsp), %r11	# r11 = C
	movq	96(%rsp), %r8	# r8 = D

	movq	$0, %rsi		# i
.Lp2_i2:
	cmpq	%rbx, %rsi
	jge	.Lp2_done
	movq	$0, %rcx		# j
.Lp2_j2:
	cmpq	%r13, %rcx
	jge	.Lp2_next_i2
	pxor	%xmm0, %xmm0
	movq	$0, %rdx		# k
.Lp2_k2:
	cmpq	%r14, %rdx
	jge	.Lp2_end_k2
	# C[i*nm + k]
	movq	%rsi, %rax
	imulq	%r14, %rax
	addq	%rdx, %rax
	shlq	$3, %rax
	addq	%r11, %rax
	movsd	(%rax), %xmm1
	# D[k*nl + j]
	movq	%rdx, %rax
	imulq	%r13, %rax
	addq	%rcx, %rax
	shlq	$3, %rax
	addq	%r8, %rax
	movsd	(%rax), %xmm2
	mulpd	%xmm2, %xmm1
	addpd	%xmm1, %xmm0
	incq	%rdx
	jmp	.Lp2_k2
.Lp2_end_k2:
	# Store F[i*nl + j]
	movq	%rsi, %rax
	imulq	%r13, %rax
	addq	%rcx, %rax
	shlq	$3, %rax
	addq	%rax, %rax	# No, just add F's base
	# F's base is in rax? No, rax was just used. Let me load F's base.
	# F is at [rsp+80]. Let me load it.
	movq	80(%rsp), %rax
	movq	%rsi, %rax
	imulq	%r13, %rax
	addq	%rcx, %rax
	shlq	$3, %rax
	addq	%rax, %rax	# Still wrong
	# Let me just do it cleanly:
	movq	80(%rsp), %r11	# r11 = F (temporarily)
	movq	%rsi, %rax
	imulq	%r13, %rax
	addq	%rcx, %rax
	shlq	$3, %rax
	addq	%r11, %rax
	movsd	%xmm0, (%rax)
	incq	%rcx
	jmp	.Lp2_j2
.Lp2_next_i2:
	incq	%rsi
	jmp	.Lp2_i2
.Lp2_done:

	# Phase 3: G = E * F
	# G[i,j] = sum_{k=0}^{nj-1} E[i*nj+k] * F[k*nl+j]
	# E in r10, F at [rsp+80], G in rdx
	movq	80(%rsp), %r11	# r11 = F

	movq	$0, %rsi		# i (over ni)
.Lp3_i:
	cmpq	%r15, %rsi
	jge	.Lp3_done
	movq	$0, %rcx		# j (over nl)
.Lp3_j:
	cmpq	%r13, %rcx
	jge	.Lp3_next_i
	pxor	%xmm0, %xmm0
	movq	$0, %rdx		# k (over nj) - but rdx held G! Save G first.
	# Actually rdx still holds G from earlier. Let me save it.
	movq	%rdx, %r8		# r8 = G (save)
.Lp3_k:
	cmpq	%rbx, %rdx
	jge	.Lp3_end_k
	# E[i*nj + k]
	movq	%rsi, %rax
	imulq	%rbx, %rax
	addq	%rdx, %rax
	shlq	$3, %rax
	addq	%r10, %rax
	movsd	(%rax), %xmm1
	# F[k*nl + j]
	movq	%rdx, %rax
	imulq	%r13, %rax
	addq	%rcx, %rax
	shlq	$3, %rax
	addq	%r11, %rax
	movsd	(%rax), %xmm2
	mulpd	%xmm2, %xmm1
	addpd	%xmm1, %xmm0
	incq	%rdx
	jmp	.Lp3_k
.Lp3_end_k:
	# Store G[i*nl + j]
	movq	%rsi, %rax
	imulq	%r13, %rax
	addq	%rcx, %rax
	shlq	$3, %rax
	addq	%r8, %rax		# r8 = G
	movsd	%xmm0, (%rax)
	incq	%rcx
	jmp	.Lp3_j
.Lp3_next_i:
	incq	%rsi
	jmp	.Lp3_i
.Lp3_done:

	# Epilogue
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret

	.size mm3, .-mm3
