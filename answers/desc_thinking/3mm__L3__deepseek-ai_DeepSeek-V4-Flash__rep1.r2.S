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

	# Save dimensions
	movq  %rdi, %r12        # ni
	movq  %rsi, %r13        # nj
	movq  %rdx, %r14        # nk
	movq  %rcx, %r15        # nl
	movq  %r8,  %rbx        # nm

	# Pointers: E=r9, A=16(%rbp), B=24(%rbp), F=32(%rbp), C=40(%rbp), D=48(%rbp), G=56(%rbp)
	movq  %r9,  %r10        # E
	movq  16(%rbp), %r11    # A
	movq  24(%rbp), %rdx    # B
	movq  32(%rbp), %rdi    # F
	movq  40(%rbp), %rax    # C
	movq  48(%rbp), %rsi    # D
	movq  56(%rbp), %r8     # G

	# Save pointers in callee-saved registers (we need more)
	# r10 = E, r11 = A, but rdx/rdi/rsi may be clobbered, so move to callee-saved
	movq  %r10, %rbp-8(%rsp)  # Save E (will use stack slot)
	movq  %r11, %rbp-16(%rsp) # Save A
	movq  %rdx, %rbp-24(%rsp) # Save B
	movq  %rdi, %rbp-32(%rsp) # Save F
	movq  %rax, %rbp-40(%rsp) # Save C
	movq  %rsi, %rbp-48(%rsp) # Save D
	movq  %r8,  %rbp-56(%rsp) # Save G

	# ---- Compute E = A * B   (E is ni x nj) ----
	movq  $0, %rcx           # i = 0
.L_AB_i:
	cmpq  %r12, %rcx
	jge   .L_AB_done
	movq  $0, %rdx           # j = 0
.L_AB_j:
	cmpq  %r13, %rdx
	jge   .L_AB_next_i
	xorpd %xmm0, %xmm0
	movq  $0, %rsi           # k = 0
.L_AB_k:
	cmpq  %r14, %rsi
	jge   .L_AB_store
	# A[i][k] = A + (i*nk + k)*8
	movq  %rcx, %rax
	imulq %r14, %rax
	addq  %rsi, %rax
	shlq  $3, %rax
	addq  %rbp-16(%rsp), %rax
	movsd (%rax), %xmm1
	# B[k][j] = B + (k*nj + j)*8
	movq  %rsi, %rax
	imulq %r13, %rax
	addq  %rdx, %rax
	shlq  $3, %rax
	addq  %rbp-24(%rsp), %rax
	movsd (%rax), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	incq  %rsi
	jmp   .L_AB_k
.L_AB_store:
	# E[i][j] = E + (i*nj + j)*8
	movq  %rcx, %rax
	imulq %r13, %rax
	addq  %rdx, %rax
	shlq  $3, %rax
	addq  %rbp-8(%rsp), %rax
	movsd %xmm0, (%rax)
	incq  %rdx
	jmp   .L_AB_j
.L_AB_next_i:
	incq  %rcx
	jmp   .L_AB_i
.L_AB_done:

	# ---- Compute F = C * D   (F is nj x nl) ----
	movq  $0, %rcx           # i = 0 (nj)
.L_CD_i:
	cmpq  %r13, %rcx
	jge   .L_CD_done
	movq  $0, %rdx           # j = 0 (nl)
.L_CD_j:
	cmpq  %r15, %rdx
	jge   .L_CD_next_i
	xorpd %xmm0, %xmm0
	movq  $0, %rsi           # k = 0 (nm)
.L_CD_k:
	cmpq  %rbx, %rsi
	jge   .L_CD_store
	# C[i][k] = C + (i*nm + k)*8
	movq  %rcx, %rax
	imulq %rbx, %rax
	addq  %rsi, %rax
	shlq  $3, %rax
	addq  %rbp-40(%rsp), %rax
	movsd (%rax), %xmm1
	# D[k][j] = D + (k*nl + j)*8
	movq  %rsi, %rax
	imulq %r15, %rax
	addq  %rdx, %rax
	shlq  $3, %rax
	addq  %rbp-48(%rsp), %rax
	movsd (%rax), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	incq  %rsi
	jmp   .L_CD_k
.L_CD_store:
	# F[i][j] = F + (i*nl + j)*8
	movq  %rcx, %rax
	imulq %r15, %rax
	addq  %rdx, %rax
	shlq  $3, %rax
	addq  %rbp-32(%rsp), %rax
	movsd %xmm0, (%rax)
	incq  %rdx
	jmp   .L_CD_j
.L_CD_next_i:
	incq  %rcx
	jmp   .L_CD_i
.L_CD_done:

	# ---- Compute G = E * F   (G is ni x nl) ----
	movq  $0, %rcx           # i = 0 (ni)
.L_G_i:
	cmpq  %r12, %rcx
	jge   .L_G_done
	movq  $0, %rdx           # j = 0 (nl)
.L_G_j:
	cmpq  %r15, %rdx
	jge   .L_G_next_i
	xorpd %xmm0, %xmm0
	movq  $0, %rsi           # k = 0 (nj)
.L_G_k:
	cmpq  %r13, %rsi
	jge   .L_G_store
	# E[i][k] = E + (i*nj + k)*8
	movq  %rcx, %rax
	imulq %r13, %rax
	addq  %rsi, %rax
	shlq  $3, %rax
	addq  %rbp-8(%rsp), %rax
	movsd (%rax), %xmm1
	# F[k][j] = F + (k*nl + j)*8
	movq  %rsi, %rax
	imulq %r15, %rax
	addq  %rdx, %rax
	shlq  $3, %rax
	addq  %rbp-32(%rsp), %rax
	movsd (%rax), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	incq  %rsi
	jmp   .L_G_k
.L_G_store:
	# G[i][j] = G + (i*nl + j)*8
	movq  %rcx, %rax
	imulq %r15, %rax
	addq  %rdx, %rax
	shlq  $3, %rax
	addq  %rbp-56(%rsp), %rax
	movsd %xmm0, (%rax)
	incq  %rdx
	jmp   .L_G_j
.L_G_next_i:
	incq  %rcx
	jmp   .L_G_i
.L_G_done:

	# Epilogue
	popq  %r15
	popq  %r14
	popq  %r13
	popq  %r12
	popq  %rbx
	popq  %rbp
	ret
