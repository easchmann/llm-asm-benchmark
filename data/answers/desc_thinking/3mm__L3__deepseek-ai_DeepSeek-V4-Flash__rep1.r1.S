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
	subq  $8, %rsp

	# Save dimensions
	movq  %rdi, %r12        # ni
	movq  %rsi, %r13        # nj
	movq  %rdx, %r14        # nk
	movq  %rcx, %r15        # nl
	movq  %r8,  %rbx        # nm

	# Load pointers (A at 16(%rbp), B at 24(%rbp), F at 32(%rbp), C at 40(%rbp), D at 48(%rbp), G at 56(%rbp))
	movq  16(%rbp), %r10    # A
	movq  24(%rbp), %r11    # B
	movq  32(%rbp), %r9     # F
	movq  40(%rbp), %rax    # C
	movq  48(%rbp), %rdx    # D
	movq  56(%rbp), %r8     # G

	# We have:
	# r12=ni, r13=nj, r14=nk, r15=nl, rbx=nm
	# r10=A, r11=B, r9=F, rax=C, rdx=D, r8=G
	# E is the first pointer argument (already in r9? no, r9 is F)
	# Actually in the calling convention, E was passed in r9, so we need to preserve it.
	# We already used r9 for F. Let's save E somewhere.

	# Move E to a callee-saved register (we'll use rbp-8)
	movq  %r9, -8(%rbp)     # save E

	# ---- Compute E = A * B   (E is ni x nj) ----
	movq  $0, %rdi           # i = 0
.L_AB_i:
	cmpq  %r12, %rdi
	jge   .L_AB_done
	movq  $0, %rsi           # j = 0
.L_AB_j:
	cmpq  %r13, %rsi
	jge   .L_AB_next_i
	xorpd %xmm0, %xmm0
	movq  $0, %rcx           # k = 0
.L_AB_k:
	cmpq  %r14, %rcx
	jge   .L_AB_store
	# A[i][k]
	movq  %rdi, %rax
	imulq %r14, %rax
	addq  %rcx, %rax
	shlq  $3, %rax
	addq  %r10, %rax
	movsd (%rax), %xmm1
	# B[k][j]
	movq  %rcx, %rdx
	imulq %r13, %rdx
	addq  %rsi, %rdx
	shlq  $3, %rdx
	addq  %r11, %rdx
	movsd (%rdx), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	incq  %rcx
	jmp   .L_AB_k
.L_AB_store:
	# E[i][j] = xmm0
	movq  %rdi, %rax
	imulq %r13, %rax
	addq  %rsi, %rax
	shlq  $3, %rax
	movq  -8(%rbp), %rdx
	addq  %rax, %rdx
	movsd %xmm0, (%rdx)
	incq  %rsi
	jmp   .L_AB_j
.L_AB_next_i:
	incq  %rdi
	jmp   .L_AB_i
.L_AB_done:

	# ---- Compute F = C * D   (F is nj x nl) ----
	# rax=C, rdx=D, r9=F (we have rax for C, rdx for D, but r9 is F)
	# We already have: r10=C from earlier? Actually we loaded C into rax. Let's reload.
	movq  40(%rbp), %r10   # C
	movq  48(%rbp), %r11   # D
	movq  32(%rbp), %r9    # F

	movq  $0, %rdi          # i = 0 (nj)
.L_CD_i:
	cmpq  %r13, %rdi
	jge   .L_CD_done
	movq  $0, %rsi          # j = 0 (nl)
.L_CD_j:
	cmpq  %r15, %rsi
	jge   .L_CD_next_i
	xorpd %xmm0, %xmm0
	movq  $0, %rcx          # k = 0 (nm)
.L_CD_k:
	cmpq  %rbx, %rcx
	jge   .L_CD_store
	# C[i][k]
	movq  %rdi, %rax
	imulq %rbx, %rax
	addq  %rcx, %rax
	shlq  $3, %rax
	addq  %r10, %rax
	movsd (%rax), %xmm1
	# D[k][j]
	movq  %rcx, %rdx
	imulq %r15, %rdx
	addq  %rsi, %rdx
	shlq  $3, %rdx
	addq  %r11, %rdx
	movsd (%rdx), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	incq  %rcx
	jmp   .L_CD_k
.L_CD_store:
	movq  %rdi, %rax
	imulq %r15, %rax
	addq  %rsi, %rax
	shlq  $3, %rax
	addq  %r9, %rax
	movsd %xmm0, (%rax)
	incq  %rsi
	jmp   .L_CD_j
.L_CD_next_i:
	incq  %rdi
	jmp   .L_CD_i
.L_CD_done:

	# ---- Compute G = E * F   (G is ni x nl) ----
	# E = -8(%rbp), F = 32(%rbp), G = r8 (already loaded)
	movq  -8(%rbp), %r10   # E
	movq  32(%rbp), %r11   # F

	movq  $0, %rdi          # i = 0 (ni)
.L_G_i:
	cmpq  %r12, %rdi
	jge   .L_G_done
	movq  $0, %rsi          # j = 0 (nl)
.L_G_j:
	cmpq  %r15, %rsi
	jge   .L_G_next_i
	xorpd %xmm0, %xmm0
	movq  $0, %rcx          # k = 0 (nj)
.L_G_k:
	cmpq  %r13, %rcx
	jge   .L_G_store
	# E[i][k]
	movq  %rdi, %rax
	imulq %r13, %rax
	addq  %rcx, %rax
	shlq  $3, %rax
	addq  %r10, %rax
	movsd (%rax), %xmm1
	# F[k][j]
	movq  %rcx, %rdx
	imulq %r15, %rdx
	addq  %rsi, %rdx
	shlq  $3, %rdx
	addq  %r11, %rdx
	movsd (%rdx), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	incq  %rcx
	jmp   .L_G_k
.L_G_store:
	movq  %rdi, %rax
	imulq %r15, %rax
	addq  %rsi, %rax
	shlq  $3, %rax
	addq  %r8, %rax
	movsd %xmm0, (%rax)
	incq  %rsi
	jmp   .L_G_j
.L_G_next_i:
	incq  %rdi
	jmp   .L_G_i
.L_G_done:

	# Epilogue
	movq  %rbp, %rsp
	popq  %r15
	popq  %r14
	popq  %r13
	popq  %r12
	popq  %rbx
	popq  %rbp
	ret
