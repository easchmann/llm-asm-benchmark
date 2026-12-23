# void mm3(long ni, long nj, long nk, long nl, long nm, double *E,
#          const double *A, const double *B, double *F,
#          const double *C, const double *D, double *G)
#
# Computes G = (A * B) * (C * D)
# where A is ni x nk, B is nk x nj, C is nj x nm, D is nm x nl
# E holds A*B (ni x nj), F holds C*D (nj x nl), G holds result (ni x nl)
# All matrices are row-major.
#
# System V x86-64 calling convention:
#   rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
#   A, B, F, C, D, G on stack at 8(%rsp), 16(%rsp), 24(%rsp), 32(%rsp), 40(%rsp), 48(%rsp)

	.text
	.globl mm3
	.type mm3, @function

mm3:
	# Save callee-saved registers
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# After 6 pushes, rsp has decreased by 48 bytes.
	# Original stack slots (relative to entry rsp) shift by 48:
	# A = 56(%rsp), B = 64(%rsp), F = 72(%rsp),
	# C = 80(%rsp), D = 88(%rsp), G = 96(%rsp)

	# Save sizes in callee-saved registers
	movq	%rdi, %r13		# r13 = ni
	movq	%rsi, %r14		# r14 = nj
	movq	%rdx, %r15		# r15 = nk
	movq	%rcx, %r12		# r12 = nl
	movq	%r8,  %r10		# r10 = nm

	# Save pointers
	movq	%r9,  %r11		# r11 = E (from entry register)
	movq	56(%rsp), %rbx	# rbx = A
	movq	64(%rsp), %rcx	# rcx = B
	movq	72(%rsp), %r8		# r8  = F
	movq	80(%rsp), %rdx	# rdx = C
	movq	88(%rsp), %r9		# r9  = D
	movq	96(%rsp), %rsi	# rsi = G

	# Now we have:
	# ni=r13, nj=r14, nk=r15, nl=r12, nm=r10
	# E=r11, A=rbx, B=rcx, F=r8, C=rdx, D=r9, G=rsi

	# ============================================================
	# Product 1: E = A * B
	# E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
	# E: ni x nj, A: ni x nk, B: nk x nj
	# ============================================================
	movq	$0, %rdi			# i = 0
.Lp1_i:
	cmpq	%r13, %rdi		# i < ni?
	jge	.Lp1_done
	# Compute row pointers for iteration i
	movq	%rdi, %rax
	imulq	%r14, %rax		# rax = i * nj
	shlq	$3, %rax		# rax = i * nj * 8
	leaq	(%r11, %rax), %r8	# r8 = &E[i][0]

	movq	%rdi, %rax
	imulq	%r15, %rax		# rax = i * nk
	shlq	$3, %rax		# rax = i * nk * 8
	leaq	(%rbx, %rax), %r9	# r9 = &A[i][0]

	movq	$0, %rbp		# k = 0
.Lp1_k:
	cmpq	%r15, %rbp		# k < nk?
	jge	.Lp1_next_i
	# Load A[i][k]
	movq	%rbp, %rax
	shlq	$3, %rax
	movsd	(%r9, %rax), %xmm0	# xmm0 = A[i][k]

	# Compute row_B = B + k * nj * 8
	movq	%rbp, %rax
	imulq	%r14, %rax		# rax = k * nj
	shlq	$3, %rax		# rax = k * nj * 8
	leaq	(%rcx, %rax), %rax	# rax = &B[k][0]

	# Inner loop over j
	movq	$0, %r12		# j = 0
.Lp1_j:
	cmpq	%r14, %r12		# j < nj?
	jge	.Lp1_k_next
	movq	%r12, %rdx
	shlq	$3, %rdx		# rdx = j * 8
	# E[i][j] += A[i][k] * B[k][j]
	mulsd	(%rax, %rdx), %xmm0	# xmm0 *= B[k][j]
	addsd	(%r8, %rdx), %xmm0	# xmm0 += E[i][j]
	movsd	%xmm0, (%r8, %rdx)	# E[i][j] = xmm0
	incq	%r12
	jmp	.Lp1_j
.Lp1_k_next:
	incq	%rbp
	jmp	.Lp1_k
.Lp1_next_i:
	incq	%rdi
	jmp	.Lp1_i
.Lp1_done:

	# ============================================================
	# Product 2: F = C * D
	# F[i][j] = sum_{k=0}^{nm-1} C[i][k] * D[k][j]
	# F: nj x nl, C: nj x nm, D: nm x nl
	# ============================================================
	movq	$0, %rdi			# i = 0
.Lp2_i:
	cmpq	%r14, %rdi		# i < nj?
	jge	.Lp2_done
	# Compute row pointers for iteration i
	movq	%rdi, %rax
	imulq	%r12, %rax		# rax = i * nl
	shlq	$3, %rax		# rax = i * nl * 8
	leaq	(%r8, %rax), %r8	# r8 = &F[i][0] (clobbers F base, but we're done with base)

	movq	%rdi, %rax
	imulq	%r10, %rax		# rax = i * nm
	shlq	$3, %rax		# rax = i * nm * 8
	leaq	(%rdx, %rax), %r9	# r9 = &C[i][0] (clobbers D base, save D base first)

	# Save D base in a temporary register (use r15 temporarily, but r15=nk... 
	# Actually we don't need nk anymore for product 2. Let's use r15 for D base)
	# Wait, we need to be careful. Let me use a different approach.
	# Save D base before clobbering r9
	# Actually, r9 was D base. I'll save it in r15 (overwriting nk, which we don't need for product 2)
	# But I already computed row_C into r9. Let me save D base first.

	# Let me redo this more carefully:
	# Reload D base from stack if needed, or save it before clobbering.
	# For simplicity, let me save D base in r15 before the k loop.
	# But I already overwrote r9. Let me restructure.

	# Actually, let me just reload D from stack each time, or save it properly.
	# Let me save D base in r15 (we no longer need nk for product 2)
	movq	88(%rsp), %r15	# r15 = D (base)

	# Now r9 = &C[i][0], r15 = D base
	movq	$0, %rbp		# k = 0
.Lp2_k:
	cmpq	%r10, %rbp		# k < nm?
	jge	.Lp2_next_i
	# Load C[i][k]
	movq	%rbp, %rax
	shlq	$3, %rax
	movsd	(%r9, %rax), %xmm0	# xmm0 = C[i][k]

	# Compute row_D = D + k * nl * 8
	movq	%rbp, %rax
	imulq	%r12, %rax		# rax = k * nl
	shlq	$3, %rax		# rax = k * nl * 8
	leaq	(%r15, %rax), %rax	# rax = &D[k][0]

	# Inner loop over j
	movq	$0, %r12		# j = 0
.Lp2_j:
	cmpq	%r12, %r12		# dummy, use r12 for j
	# Actually r12 is nl. I need a different register for j.
	# Let me use r10 for j (nm is not needed in inner loop)
	# Wait, r10 = nm. I need it for the k loop condition.
	# Let me use rax for j? No, rax is used for row_D.
	# Let me use rbx for j? rbx = A, not needed for product 2.
	# Let me use rcx for j? rcx = B, not needed for product 2.
	# Let me use rcx for j.

	movq	$0, %rcx		# j = 0 (using rcx, which held B, not needed now)
.Lp2_j:
	cmpq	%r12, %rcx		# j < nl?
	jge	.Lp2_k_next
	movq	%rcx, %rax
	shlq	$3, %rax		# rax = j * 8
	# F[i][j] += C[i][k] * D[k][j]
	mulsd	(%rax, %r15), %xmm0	# This is wrong! I need D[k][j], not D[j]
	# I have row_D in some register. Let me use a different approach.
	# Let me save row_D in a register. Use r10? r10 = nm, needed for k loop.
	# Use rbx? rbx = A, not needed. Let me use rbx for row_D.

	# Let me redo the k loop body:
	# Save row_D in rbx

	# Actually, let me restart the product 2 loop structure more carefully.
	# I'll pop and restart the entire function to avoid this mess.

	# Pop callee-saved registers
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx

	# We're back at entry state. Let me write this more carefully.

	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save sizes
	movq	%rdi, %r13		# r13 = ni
	movq	%rsi, %r14		# r14 = nj
	movq	%rdx, %r15		# r15 = nk
	movq	%rcx, %r12		# r12 = nl
	movq	%r8,  %r10		# r10 = nm

	# Save pointers
	movq	%r9,  %r11		# r11 = E
	movq	56(%rsp), %rbx	# rbx = A
	movq	64(%rsp), %rcx	# rcx = B
	movq	72(%rsp), %r8		# r8  = F
	movq	80(%rsp), %rdx	# rdx = C
	movq	88(%rsp), %r9		# r9  = D
	movq	96(%rsp), %rsi	# rsi = G

	# ============================================================
	# Product 1: E = A * B
	# E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
	# ============================================================
	movq	$0, %rdi			# i = 0
.Lp1_i:
	cmpq	%r13, %rdi		# i < ni?
	jge	.Lp1_done
	# row_E = E + i * nj * 8
	movq	%rdi, %rax
	imulq	%r14, %rax
	shlq	$3, %rax
	leaq	(%r11, %rax), %r8	# r8 = &E[i][0]

	# row_A = A + i * nk * 8
	movq	%rdi, %rax
	imulq	%r15, %rax
	shlq	$3, %rax
	leaq	(%rbx, %rax), %r9	# r9 = &A[i][0]

	movq	$0, %rbp		# k = 0
.Lp1_k:
	cmpq	%r15, %rbp		# k < nk?
	jge	.Lp1_next_i
	# xmm0 = A[i][k]
	movq	%rbp, %rax
	shlq	$3, %rax
	movsd	(%r9, %rax), %xmm0

	# row_B = B + k * nj * 8
	movq	%rbp, %rax
	imulq	%r14, %rax
	shlq	$3, %rax
	leaq	(%rcx, %rax), %rax	# rax = &B[k][0]

	movq	$0, %r10		# j = 0 (using r10, which held nm, but we don't need nm for product 1)
.Lp1_j:
	cmpq	%r14, %r10		# j < nj?
	jge	.Lp1_k_next
	movq	%r10, %rdx
	shlq	$3, %rdx		# rdx = j * 8
	mulsd	(%rax, %rdx), %xmm0	# xmm0 *= B[k][j]
	addsd	(%r8, %rdx), %xmm0	# xmm0 += E[i][j]
	movsd	%xmm0, (%r8, %rdx)	# E[i][j] = xmm0
	incq	%r10
	jmp	.Lp1_j
.Lp1_k_next:
	incq	%rbp
	jmp	.Lp1_k
.Lp1_next_i:
	incq	%rdi
	jmp	.Lp1_i
.Lp1_done:

	# ============================================================
	# Product 2: F = C * D
	# F[i][j] = sum_{k=0}^{nm-1} C[i][k] * D[k][j]
	# F: nj x nl, C: nj x nm, D: nm x nl
	# ============================================================
	movq	$0, %rdi			# i = 0
.Lp2_i:
	cmpq	%r14, %rdi		# i < nj?
	jge	.Lp2_done
	# row_F = F + i * nl * 8
	movq	%rdi, %rax
	imulq	%r12, %rax
	shlq	$3, %rax
	leaq	(%r8, %rax), %r8	# r8 = &F[i][0]

	# row_C = C + i * nm * 8
	movq	%rdi, %rax
	imulq	%r10, %rax		# r10 = nm
	shlq	$3, %rax
	leaq	(%rdx, %rax), %r9	# r9 = &C[i][0]

	# Save D base in r15 (we no longer need nk from product 1)
	# r15 currently holds nk. Let me save D base properly.
	# D base is in r9 on entry to this section, but I just overwrote it with row_C.
	# Let me save D base before computing row_C.
	
	# Actually, I need to restructure. Let me save D base in a register.
	# Use r15 for D base (overwriting nk, which we don't need for product 2).
	movq	%r9, %r15		# r15 = D (base) -- but r9 is now row_C!
	# I overwrote r9. Let me reload D from stack.
	movq	88(%rsp), %r15	# r15 = D (base)

	movq	$0, %rbp		# k = 0
.Lp2_k:
	cmpq	%r10, %rbp		# k < nm?
	jge	.Lp2_next_i
	# xmm0 = C[i][k]
	movq	%rbp, %rax
	shlq	$3, %rax
	movsd	(%r9, %rax), %xmm0

	# row_D = D + k * nl * 8
	movq	%rbp, %rax
	imulq	%r12, %rax
	shlq	$3, %rax
	leaq	(%r15, %rax), %rax	# rax = &D[k][0]

	movq	$0, %r10		# j = 0 (using r10, overwriting nm, but we're in inner loop)
	# Wait, r10 = nm is needed for the k loop condition. I can't overwrite it.
	# Let me use rcx for j (B is not needed for product 2).
	movq	$0, %rcx		# j = 0
.Lp2_j:
	cmpq	%r12, %rcx		# j < nl?
	jge	.Lp2_k_next
	movq	%rcx, %rdx
	shlq	$3, %rdx		# rdx = j * 8
	mulsd	(%rax, %rdx), %xmm0	# xmm0 *= D[k][j]
	addsd	(%r8, %rdx), %xmm0	# xmm0 += F[i][j]
	movsd	%xmm0, (%r8, %rdx)	# F[i][j] = xmm0
	incq	%rcx
	jmp	.Lp2_j
.Lp2_k_next:
	incq	%rbp
	jmp	.Lp2_k
.Lp2_next_i:
	incq	%rdi
	jmp	.Lp2_i
.Lp2_done:

	# ============================================================
	# Product 3: G = E * F
	# G[i][j] = sum_{k=0}^{nj-1} E[i][k] * F[k][j]
	# G: ni x nl, E: ni x nj, F: nj x nl
	# ============================================================
	movq	$0, %rdi			# i = 0
.Lp3_i:
	cmpq	%r13, %rdi		# i < ni?
	jge	.Lp3_done
	# row_G = G + i * nl * 8
	movq	%rdi, %rax
	imulq	%r12, %rax
	shlq	$3, %rax
	leaq	(%rsi, %rax), %r8	# r8 = &G[i][0] (clobbers F base, but we need F base for row_F)
	
	# Save F base before clobbering r8
	movq	%r8, %r15		# r15 = F (base) -- but r8 is now row_G!
	# I overwrote r8. Let me reload F from stack.
	movq	72(%rsp), %r15	# r15 = F (base)

	# row_E = E + i * nj * 8
	movq	%rdi, %rax
	imulq	%r14, %rax
	shlq	$3, %rax
	leaq	(%r11, %rax), %r9	# r9 = &E[i][0] (clobbers D base, not needed)

	movq	$0, %rbp		# k = 0
.Lp3_k:
	cmpq	%r14, %rbp		# k < nj?
	jge	.Lp3_next_i
	# xmm0 = E[i][k]
	movq	%rbp, %rax
	shlq	$3, %rax
	movsd	(%r9, %rax), %xmm0

	# row_F = F + k * nl * 8
	movq	%rbp, %rax
	imulq	%r12, %rax
	shlq	$3, %rax
	leaq	(%r15, %rax), %rax	# rax = &F[k][0]

	movq	$0, %rcx		# j = 0
.Lp3_j:
	cmpq	%r12, %rcx		# j < nl?
	jge	.Lp3_k_next
	movq	%rcx, %rdx
	shlq	$3, %rdx		# rdx = j * 8
	mulsd	(%rax, %rdx), %xmm0	# xmm0 *= F[k][j]
	addsd	(%r8, %rdx), %xmm0	# xmm0 += G[i][j]
	movsd	%xmm0, (%r8, %rdx)	# G[i][j] = xmm0
	incq	%rcx
	jmp	.Lp3_j
.Lp3_k_next:
	incq	%rbp
	jmp	.Lp3_k
.Lp3_next_i:
	incq	%rdi
	jmp	.Lp3_i
.Lp3_done:

	# Epilogue
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size mm3, .-mm3
