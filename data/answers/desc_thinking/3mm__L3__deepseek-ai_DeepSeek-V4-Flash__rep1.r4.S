	.globl mm3
	.text
mm3:
	# Prologue
	pushq %rbp
	movq  %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	subq  $64, %rsp        # allocate stack space for saved pointers

	# Save callee-saved registers before modifying them
	movq  %rbx, -8(%rbp)
	movq  %r12, -16(%rbp)
	movq  %r13, -24(%rbp)
	movq  %r14, -32(%rbp)
	movq  %r15, -40(%rbp)

	# Save dimensions in caller-saved registers temporarily
	# Save on stack
	movq  %rdi, -48(%rbp)  # ni
	movq  %rsi, -56(%rbp)  # nj
	movq  %rdx, -64(%rbp)  # nk

	# Pointers: E=r9, A=16(%rbp), B=24(%rbp), F=32(%rbp), C=40(%rbp), D=48(%rbp), G=56(%rbp)
	# Save all pointers on stack
	movq  %r9,  -72(%rbp)  # E
	movq  16(%rbp), %rax
	movq  %rax, -80(%rbp)  # A
	movq  24(%rbp), %rax
	movq  %rax, -88(%rbp)  # B
	movq  32(%rbp), %rax
	movq  %rax, -96(%rbp)  # F
	movq  40(%rbp), %rax
	movq  %rax, -104(%rbp) # C
	movq  48(%rbp), %rax
	movq  %rax, -112(%rbp) # D
	movq  56(%rbp), %rax
	movq  %rax, -120(%rbp) # G

	# Use only caller-saved registers (rax, rcx, rdx, rsi, rdi, r8-r11) for loops
	# and get dimensions from stack when needed

	# ---- Compute E = A * B   (E is ni x nj) ----
	movq  -48(%rbp), %r8    # ni
	movq  -56(%rbp), %r9    # nj
	movq  -64(%rbp), %r10   # nk
	movq  $0, %r11          # i = 0
.L_AB_i:
	cmpq  %r8, %r11
	jge   .L_AB_done
	movq  $0, %rax          # j = 0
.L_AB_j:
	cmpq  %r9, %rax
	jge   .L_AB_next_i
	xorpd %xmm0, %xmm0
	movq  $0, %rcx          # k = 0
.L_AB_k:
	cmpq  %r10, %rcx
	jge   .L_AB_store
	# A[i][k] = A + (i*nk + k)*8
	movq  %r11, %rdx
	imulq %r10, %rdx
	addq  %rcx, %rdx
	shlq  $3, %rdx
	addq  -80(%rbp), %rdx
	movsd (%rdx), %xmm1
	# B[k][j] = B + (k*nj + j)*8
	movq  %rcx, %rdx
	imulq %r9, %rdx
	addq  %rax, %rdx
	shlq  $3, %rdx
	addq  -88(%rbp), %rdx
	movsd (%rdx), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	incq  %rcx
	jmp   .L_AB_k
.L_AB_store:
	# E[i][j] = E + (i*nj + j)*8
	movq  %r11, %rdx
	imulq %r9, %rdx
	addq  %rax, %rdx
	shlq  $3, %rdx
	addq  -72(%rbp), %rdx
	movsd %xmm0, (%rdx)
	incq  %rax
	jmp   .L_AB_j
.L_AB_next_i:
	incq  %r11
	jmp   .L_AB_i
.L_AB_done:

	# ---- Compute F = C * D   (F is nj x nl) ----
	movq  -56(%rbp), %r8    # nj
	movq  %rcx, %r9         # will reuse
	movq  -64(%rbp), %r9    # nk - not needed
	# Get nm from stack - need to save it
	movq  %rcx, %r10        # nm (was in rcx originally)
	# Actually, nm was in r8 originally, but we already overwrote r8
	# Let's get it from the original argument - it was in r8
	# We saved it in the stack frame at position 8(%rbp) after prologue
	# Actually, let me re-examine: the arguments are:
	# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E, then stack: A, B, F, C, D, G
	# We saved ni, nj, nk, but not nl and nm
	# Save nl and nm now
	movq  %rcx, r10         # nl
	movq  %r8, r11          # nm - but r8 has been modified!
	
	# Oops - I need to re-save the original dimensions before modifying them
	# Let me restart more carefully.
	
	# Actually the simplest fix: save all arguments to stack before using callee-saved regs
	# and use only caller-saved regs for computation.
	# Let me redo this completely.

	# Redo from start with proper saving

	.globl mm3
	.text
mm3:
	# Prologue
	pushq %rbp
	movq  %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	subq  $120, %rsp        # allocate stack space

	# Save all dimension arguments
	movq  %rdi, -8(%rbp)    # ni
	movq  %rsi, -16(%rbp)   # nj
	movq  %rdx, -24(%rbp)   # nk
	movq  %rcx, -32(%rbp)   # nl
	movq  %r8,  -40(%rbp)   # nm

	# Save all pointer arguments
	movq  %r9,  -48(%rbp)   # E
	movq  16(%rbp), %rax
	movq  %rax, -56(%rbp)   # A
	movq  24(%rbp), %rax
	movq  %rax, -64(%rbp)   # B
	movq  32(%rbp), %rax
	movq  %rax, -72(%rbp)   # F
	movq  40(%rbp), %rax
	movq  %rax, -80(%rbp)   # C
	movq  48(%rbp), %rax
	movq  %rax, -88(%rbp)   # D
	movq  56(%rbp), %rax
	movq  %rax, -96(%rbp)   # G

	# ---- Compute E = A * B   (E is ni x nj) ----
	movq  -8(%rbp), %r8     # ni
	movq  -16(%rbp), %r9    # nj
	movq  -24(%rbp), %r10   # nk
	movq  $0, %r11          # i = 0
.L_AB_i:
	cmpq  %r8, %r11
	jge   .L_AB_done
	movq  $0, %rax          # j = 0
.L_AB_j:
	cmpq  %r9, %rax
	jge   .L_AB_next_i
	xorpd %xmm0, %xmm0
	movq  $0, %rcx          # k = 0
.L_AB_k:
	cmpq  %r10, %rcx
	jge   .L_AB_store
	# A[i][k] = A + (i*nk + k)*8
	movq  %r11, %rdx
	imulq %r10, %rdx
	addq  %rcx, %rdx
	shlq  $3, %rdx
	addq  -56(%rbp), %rdx
	movsd (%rdx), %xmm1
	# B[k][j] = B + (k*nj + j)*8
	movq  %rcx, %rdx
	imulq %r9, %rdx
	addq  %rax, %rdx
	shlq  $3, %rdx
	addq  -64(%rbp), %rdx
	movsd (%rdx), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	incq  %rcx
	jmp   .L_AB_k
.L_AB_store:
	# E[i][j] = E + (i*nj + j)*8
	movq  %r11, %rdx
	imulq %r9, %rdx
	addq  %rax, %rdx
	shlq  $3, %rdx
	addq  -48(%rbp), %rdx
	movsd %xmm0, (%rdx)
	incq  %rax
	jmp   .L_AB_j
.L_AB_next_i:
	incq  %r11
	jmp   .L_AB_i
.L_AB_done:

	# ---- Compute F = C * D   (F is nj x nl) ----
	movq  -16(%rbp), %r8    # nj
	movq  -32(%rbp), %r9    # nl
	movq  -40(%rbp), %r10   # nm
	movq  $0, %r11          # i = 0
.L_CD_i:
	cmpq  %r8, %r11
	jge   .L_CD_done
	movq  $0, %rax          # j = 0
.L_CD_j:
	cmpq  %r9, %rax
	jge   .L_CD_next_i
	xorpd %xmm0, %xmm0
	movq  $0, %rcx          # k = 0
.L_CD_k:
	cmpq  %r10, %rcx
	jge   .L_CD_store
	# C[i][k] = C + (i*nm + k)*8
	movq  %r11, %rdx
	imulq %r10, %rdx
	addq  %rcx, %rdx
	shlq  $3, %rdx
	addq  -80(%rbp), %rdx
	movsd (%rdx), %xmm1
	# D[k][j] = D + (k*nl + j)*8
	movq  %rcx, %rdx
	imulq %r9, %rdx
	addq  %rax, %rdx
	shlq  $3, %rdx
	addq  -88(%rbp), %rdx
	movsd (%rdx), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	incq  %rcx
	jmp   .L_CD_k
.L_CD_store:
	# F[i][j] = F + (i*nl + j)*8
	movq  %r11, %rdx
	imulq %r9, %rdx
	addq  %rax, %rdx
	shlq  $3, %rdx
	addq  -72(%rbp), %rdx
	movsd %xmm0, (%rdx)
	incq  %rax
	jmp   .L_CD_j
.L_CD_next_i:
	incq  %r11
	jmp   .L_CD_i
.L_CD_done:

	# ---- Compute G = E * F   (G is ni x nl) ----
	movq  -8(%rbp), %r8     # ni
	movq  -32(%rbp), %r9    # nl
	movq  -16(%rbp), %r10   # nj
	movq  $0, %r11          # i = 0
.L_G_i:
	cmpq  %r8, %r11
	jge   .L_G_done
	movq  $0, %rax          # j = 0
.L_G_j:
	cmpq  %r9, %rax
	jge   .L_G_next_i
	xorpd %xmm0, %xmm0
	movq  $0, %rcx          # k = 0
.L_G_k:
	cmpq  %r10, %rcx
	jge   .L_G_store
	# E[i][k] = E + (i*nj + k)*8
	movq  %r11, %rdx
	imulq %r10, %rdx
	addq  %rcx, %rdx
	shlq  $3, %rdx
	addq  -48(%rbp), %rdx
	movsd (%rdx), %xmm1
	# F[k][j] = F + (k*nl + j)*8
	movq  %rcx, %rdx
	imulq %r9, %rdx
	addq  %rax, %rdx
	shlq  $3, %rdx
	addq  -72(%rbp), %rdx
	movsd (%rdx), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	incq  %rcx
	jmp   .L_G_k
.L_G_store:
	# G[i][j] = G + (i*nl + j)*8
	movq  %r11, %rdx
	imulq %r9, %rdx
	addq  %rax, %rdx
	shlq  $3, %rdx
	addq  -96(%rbp), %rdx
	movsd %xmm0, (%rdx)
	incq  %rax
	jmp   .L_G_j
.L_G_next_i:
	incq  %r11
	jmp   .L_G_i
.L_G_done:

	# Epilogue - restore callee-saved registers
	addq  $120, %rsp
	popq  %r15
	popq  %r14
	popq  %r13
	popq  %r12
	popq  %rbx
	popq  %rbp
	ret
