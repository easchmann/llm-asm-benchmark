	.file	"mm3.s"
	.globl	mm3
	.type	mm3, @function
	.text
	.section .note.GNU-stack,"",@progbits

mm3:
	# Arguments:
	# %rdi = ni
	# %rsi = nj
	# %rdx = nk
	# %rcx = nl
	# %r8  = nm
	# %r9  = E (ni x nj)
	# %r10 = A (ni x nk)
	# %r11 = B (nk x nj)
	# %r12 = F (nj x nl)
	# %r13 = C (nj x nm)
	# %r14 = D (nm x nl)
	# %r15 = G (ni x nl)

	# Save callee-saved registers and set up frame
	pushq	%rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx
	subq	$8, %rsp

	movq	%rdi, %r12	# ni
	movq	%rsi, %r13	# nj
	movq	%rdx, %r14	# nk
	movq	%rcx, %r15	# nl
	movq	%r8, %rbx	# nm
	movq	%r9, %r11	# E
	movq	%r10, %r10	# A
	movq	%r11, %r11	# B (re-load since we overwrote)
	movq	%r12, %r12	# F
	movq	%r13, %r13	# C
	movq	%r14, %r14	# D
	movq	%r15, %r15	# G
	movq	%rbx, %rbx	# nm

	# Recompute:
	# %r12 = ni, %r13 = nj, %r14 = nk, %r15 = nl, %rbx = nm
	# %r11 = E, %r10 = A, %r11 = B... wait, we have a conflict.
	# Let me re-map registers more carefully.

	# Let me restart with clear register assignments:
	# %r12 = ni
	# %r13 = nj
	# %r14 = nk
	# %r15 = nl
	# %rbx = nm
	# %r11 = E
	# %r10 = A
	# %r9  = B  (was B, but we overwrote %r11... let me re-read args)
	
	# Original args:
	# %rdi=ni, %rsi=nj, %rdx=nk, %rcx=nl, %r8=nm, %r9=E, %r10=A, %r11=B, %r12=F, %r13=C, %r14=D, %r15=G

	# Save all:
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	addq	$8, %rsp
	# Oops, I already messed up. Let me write a clean version.

	# Let me start completely fresh with a simple scalar implementation first,
	# then it can be straightforward and correct.

	# Actually, let me just write a correct simple version:

	# Reload - I'll rewrite from scratch
	jmp	.Lstart

.Lstart:
	# %rdi=ni, %rsi=nj, %rdx=nk, %rcx=nl, %r8=nm
	# %r9=E, %r10=A, %r11=B, %r12=F, %r13=C, %r14=D, %r15=G

	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%r11
	pushq	%r10
	pushq	%rbx
	subq	$16, %rsp

	movq	%rdi, %r12	# ni
	movq	%rsi, %r13	# nj
	movq	%rdx, %r14	# nk
	movq	%rcx, %r15	# nl
	movq	%r8, %rbx	# nm
	movq	%r9, %r11	# E
	movq	%r10, %r10	# A
	movq	%r11, %r11	# B (oops, overwritten)

	# This is getting messy. Let me just use memory to save everything.

	# Clean restart:
	addq	$16, %rsp
	popq	%rbx
	popq	%r10
	popq	%r11
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	jmp	.Lreal_start

.Lreal_start:
	# %rdi=ni, %rsi=nj, %rdx=nk, %rcx=nl, %r8=nm
	# %r9=E, %r10=A, %r11=B, %r12=F, %r13=C, %r14=D, %r15=G

	pushq	%rbp
	movq	%rsp, %rbp
	subq	$40, %rsp

	movq	%rdi, -8(%rbp)		# ni
	movq	%rsi, -16(%rbp)		# nj
	movq	%rdx, -24(%rbp)		# nk
	movq	%rcx, -32(%rbp)		# nl
	movq	%r8, -40(%rbp)		# nm
	movq	%r9, -48(%rbp)		# E
	movq	%r10, -56(%rbp)		# A
	movq	%r11, -64(%rbp)		# B
	movq	%r12, -72(%rbp)		# F
	movq	%r13, -80(%rbp)		# C
	movq	%r14, -88(%rbp)		# D
	movq	%r15, -96(%rbp)		# G

	# Need more stack space
	# Let me use a different approach - save to specific stack locations

	# Actually, let me just write a very straightforward scalar triple-loop implementation.
	# G = (A*B) * (C*D)
	# First compute E = A*B (ni x nj), then F = C*D (nj x nl), then G = E*F (ni x nl)

	# ni = -8(%rbp), nj = -16(%rbp), nk = -24(%rbp), nl = -32(%rbp), nm = -40(%rbp)
	# E = -48(%rbp), A = -56(%rbp), B = -64(%rbp), F = -72(%rbp), C = -80(%rbp), D = -88(%rbp), G = -96(%rbp)

	# Compute E = A * B: E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
	# A is ni x nk, B is nk x nj

	# i = 0
	movq	$0, %r12			# i
	jmp	.LE_outer_cond

.LE_outer_cond:
	cmpq	-8(%rbp), %r12		# i < ni?
	jge	.LE_done			# if i >= ni, done with E

	# j = 0
	movq	$0, %r13			# j
	jmp	.LE_inner_cond

.LE_inner_cond:
	cmpq	-16(%rbp), %r13		# j < nj?
	jge	.LE_next_i

	# sum = 0.0
	movsd	$0, %xmm0			# sum = 0

	# k = 0
	movq	$0, %r14			# k
	jmp	.LE_k_cond

.LE_k_cond:
	cmpq	-24(%rbp), %r14		# k < nk?
	jge	.LE_store_E

	# A[i][k] at A + i*nk + k
	movq	-8(%rbp), %rax		# ni (not needed, just for clarity)
	movq	-8(%rbp), %rcx		# ni
	movq	-24(%rbp), %rdx		# nk
	movq	%r12, %rsi			# i
	movq	%rdx, %r8			# nk
	movq	%rsi, %rax			# i
	imulq	%r8, %rax			# i * nk
	addq	%r14, %rax			# i*nk + k
	movq	-56(%rbp), %r8		# A
	addq	%rax, %r8			# &A[i][k]
	movsd	(%r8), %xmm1		# A[i][k]

	# B[k][j] at B + k*nj + j
	movq	-16(%rbp), %rcx		# nj
	movq	%r14, %rax			# k
	imulq	%rcx, %rax			# k * nj
	addq	%r13, %rax			# k*nj + j
	movq	-64(%rbp), %r8		# B
	addq	%rax, %r8			# &B[k][j]
	movsd	(%r8), %xmm1		# B[k][j]

	mulsd	%xmm0, %xmm1		# wait, I want sum += A[i][k] * B[k][j]
	# Let me redo: load A[i][k] into xmm1, B[k][j] into xmm2, then xmm1 *= xmm2, xmm0 += xmm1

	# Redo the loop body properly
	jmp	.LE_k_loop

.LE_k_loop:
	# k is in %r14
	# A[i][k]: A + i*nk + k
	movq	-8(%rbp), %rax		# ni (unused)
	movq	-24(%rbp), %rcx		# nk
	movq	%r12, %rax			# i
	imulq	%rcx, %rax			# i * nk
	addq	%r14, %rax			# i*nk + k
	movq	-56(%rbp), %rcx		# A
	addq	%rax, %rcx			# ptr to A[i][k]
	movsd	(%rcx), %xmm1		# A[i][k]

	# B[k][j]: B + k*nj + j
	movq	-16(%rbp), %rcx		# nj
	movq	%r14, %rax			# k
	imulq	%rcx, %rax			# k * nj
	addq	%r13, %rax			# k*nj + j
	movq	-64(%rbp), %rcx		# B
	addq	%rax, %rcx			# ptr to B[k][j]
	movsd	(%rcx), %xmm2		# B[k][j]

	mulsd	%xmm1, %xmm2		# xmm2 = A[i][k] * B[k][j]
	addsd	%xmm2, %xmm0		# sum += product

	incq	%r14			# k++
	cmpq	-24(%rbp), %r14		# k < nk?
	jl	.LE_k_loop

.LE_store_E:
	# Store E[i][j] = sum
	movq	-16(%rbp), %rcx		# nj
	movq	%r12, %rax			# i
	imulq	%rcx, %rax			# i * nj
	addq	%r13, %rax			# i*nj + j
	movq	-48(%rbp), %rcx		# E
	addq	%rax, %rcx			# ptr to E[i][j]
	movsd	%xmm0, (%rcx)

	incq	%r13			# j++
	cmpq	-16(%rbp), %r13		# j < nj?
	jl	.LE_inner_cond
	jmp	.LE_next_i

.LE_next_i:
	incq	%r12			# i++
	cmpq	-8(%rbp), %r12		# i < ni?
	jl	.LE_outer_cond

.LE_done:
	# Now compute F = C * D: F[i][j] = sum_{k=0}^{nm-1} C[i][k] * D[k][j]
	# C is nj x nm, D is nm x nl

	movq	$0, %r12			# i (row of C, so 0..nj-1)
	jmp	.LF_outer_cond

.LF_outer_cond:
	cmpq	-16(%rbp), %r12		# i < nj?
	jge	.LF_done

	movq	$0, %r13			# j (column of D, 0..nl-1)
	jmp	.LF_inner_cond

.LF_inner_cond:
	cmpq	-32(%rbp), %r13		# j < nl?
	jge	.LF_next_i

	movsd	$0, %xmm0			# sum = 0
	movq	$0, %r14			# k (0..nm-1)
	jmp	.LF_k_loop

.LF_k_loop:
	# C[i][k]: C + i*nm + k
	movq	-40(%rbp), %rcx		# nm
	movq	%r12, %rax			# i
	imulq	%rcx, %rax			# i * nm
	addq	%r14, %rax			# i*nm + k
	movq	-80(%rbp), %rcx		# C
	addq	%rax, %rcx			# ptr to C[i][k]
	movsd	(%rcx), %xmm1		# C[i][k]

	# D[k][j]: D + k*nl + j
	movq	-32(%rbp), %rcx		# nl
	movq	%r14, %rax			# k
	imulq	%rcx, %rax			# k * nl
	addq	%r13, %rax			# k*nl + j
	movq	-88(%rbp), %rcx		# D
	addq	%rax, %rcx			# ptr to D[k][j]
	movsd	(%rcx), %xmm2		# D[k][j]

	mulsd	%xmm1, %xmm2		# xmm2 = C[i][k] * D[k][j]
	addsd	%xmm2, %xmm0		# sum += product

	incq	%r14
	cmpq	-40(%rbp), %r14		# k < nm?
	jl	.LF_k_loop

	# Store F[i][j]
	movq	-32(%rbp), %rcx		# nl
	movq	%r12, %rax			# i
	imulq	%rcx, %rax			# i * nl
	addq	%r13, %rax			# i*nl + j
	movq	-72(%rbp), %rcx		# F
	addq	%rax, %rcx			# ptr to F[i][j]
	movsd	%xmm0, (%rcx)

	incq	%r13
	cmpq	-32(%rbp), %r13		# j < nl?
	jl	.LF_inner_cond
	jmp	.LF_next_i

.LF_next_i:
	incq	%r12
	cmpq	-16(%rbp), %r12		# i < nj?
	jl	.LF_outer_cond

.LF_done:
	# Now compute G = E * F: G[i][j] = sum_{k=0}^{nj-1} E[i][k] * F[k][j]
	# E is ni x nj, F is nj x nl

	movq	$0, %r12			# i (0..ni-1)
	jmp	.LG_outer_cond

.LG_outer_cond:
	cmpq	-8(%rbp), %r12		# i < ni?
	jge	.LG_done

	movq	$0, %r13			# j (0..nl-1)
	jmp	.LG_inner_cond

.LG_inner_cond:
	cmpq	-32(%rbp), %r13		# j < nl?
	jge	.LG_next_i

	movsd	$0, %xmm0			# sum = 0
	movq	$0, %r14			# k (0..nj-1)
	jmp	.LG_k_loop

.LG_k_loop:
	# E[i][k]: E + i*nj + k
	movq	-16(%rbp), %rcx		# nj
	movq	%r12, %rax			# i
	imulq	%rcx, %rax			# i * nj
	addq	%r14, %rax			# i*nj + k
	movq	-48(%rbp), %rcx		# E
	addq	%rax, %rcx			# ptr to E[i][k]
	movsd	(%rcx), %xmm1		# E[i][k]

	# F[k][j]: F + k*nl + j
	movq	-32(%rbp), %rcx		# nl
	movq	%r14, %rax			# k
	imulq	%rcx, %rax			# k * nl
	addq	%r13, %rax			# k*nl + j
	movq	-72(%rbp), %rcx		# F
	addq	%rax, %rcx			# ptr to F[k][j]
	movsd	(%rcx), %xmm2		# F[k][j]

	mulsd	%xmm1, %xmm2		# xmm2 = E[i][k] * F[k][j]
	addsd	%xmm2, %xmm0		# sum += product

	incq	%r14
	cmpq	-16(%rbp), %r14		# k < nj?
	jl	.LG_k_loop

	# Store G[i][j]
	movq	-32(%rbp), %rcx		# nl
	movq	%r12, %rax			# i
	imulq	%rcx, %rax			# i * nl
	addq	%r13, %rax			# i*nl + j
	movq	-96(%rbp), %rcx		# G
	addq	%rax, %rcx			# ptr to G[i][j]
	movsd	%xmm0, (%rcx)

	incq	%r13
	cmpq	-32(%rbp), %r13		# j < nl?
	jl	.LG_inner_cond
	jmp	.LG_next_i

.LG_next_i:
	incq	%r12
	cmpq	-8(%rbp), %r12		# i < ni?
	jl	.LG_outer_cond

.LG_done:
	addq	$40, %rsp
	popq	%rbx
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%r11
	popq	%r10
	popq	%rbp
	ret

	.size	mm3, .-mm3
	.ident	"GCC: (Ubuntu 11.4.0) 11.4.0"
