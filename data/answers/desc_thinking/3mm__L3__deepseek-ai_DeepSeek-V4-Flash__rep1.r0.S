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
	subq  $8, %rsp          # alignment

	# Save arguments
	movq  %rdi, %r12        # ni
	movq  %rsi, %r13        # nj
	movq  %rdx, %r14        # nk
	movq  %rcx, %r15        # nl
	movq  %r8,  %rbx        # nm

	# Argument registers: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm
	# r9 = E, stack+16 = A, +24 = B, +32 = F, +40 = C, +48 = D, +56 = G
	movq  16(%rbp), %r10    # A
	movq  24(%rbp), %r11    # B
	movq  40(%rbp), %rax    # C
	movq  48(%rbp), %rbx    # D
	# E is %r9, F at 32(%rbp), G at 56(%rbp)

	# Compute E = A * B   (E is ni x nj)
	# Use r12=ni, r13=nj, r14=nk
	xorq  %r8, %r8          # i = 0
.L_loop_i:
	cmpq  %r12, %r8
	jge   .L_done_AB
	xorq  %r9, %r9          # j = 0
.L_loop_j:
	cmpq  %r13, %r9
	jge   .L_next_i_AB
	# compute dot product row i of A (nk) * col j of B (nk)
	xorpd %xmm0, %xmm0
	xorq  %rcx, %rcx        # k = 0
.L_loop_k_AB:
	cmpq  %r14, %rcx
	jge   .L_store_AB
	# A[i][k] at A + (i*nk + k)*8
	movq  %r8, %rax
	imulq %r14, %rax
	addq  %rcx, %rax
	shlq  $3, %rax
	addq  %r10, %rax
	movsd (%rax), %xmm1
	# B[k][j] at B + (k*nj + j)*8
	movq  %rcx, %rdx
	imulq %r13, %rdx
	addq  %r9, %rdx
	shlq  $3, %rdx
	addq  %r11, %rdx
	movsd (%rdx), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	incq  %rcx
	jmp   .L_loop_k_AB
.L_store_AB:
	# E[i][j] = result
	movq  %r8, %rax
	imulq %r13, %rax
	addq  %r9, %rax
	shlq  $3, %rax
	addq  %r9, %rax
	# Actually R9 is E, but we overwrote r9 with j, so use saved E
	movq  %r9, %rdx
	movq  %rdx, -8(%rbp)    # save j
	movq  %r8, %rax
	imulq %r13, %rax
	addq  %rdx, %rax
	shlq  $3, %rax
	movq  16(%rbp), %r9     # reload E
	addq  %rax, %r9
	movsd %xmm0, (%r9)
	movq  -8(%rbp), %r9     # restore j
	incq  %r9
	jmp   .L_loop_j
.L_next_i_AB:
	incq  %r8
	jmp   .L_loop_i
.L_done_AB:

	# Compute F = C * D   (F is nj x nl)
	movq  32(%rbp), %r9     # F
	movq  %r13, %rbx        # nj
	movq  %r15, %r14        # nl
	movq  %rbx, %r13        # save nj for later
	movq  %r14, %r15        # nl
	movq  40(%rbp), %r10    # C
	movq  48(%rbp), %r11    # D
	# Use r8 = i (nj), r9 = j (nl), r12 still ni (not needed here)
	xorq  %r8, %r8
.L_loop_i_CD:
	cmpq  %rbx, %r8
	jge   .L_done_CD
	xorq  %r9, %r9
.L_loop_j_CD:
	cmpq  %r14, %r9
	jge   .L_next_i_CD
	xorpd %xmm0, %xmm0
	xorq  %rcx, %rcx        # k = 0 (nm)
.L_loop_k_CD:
	cmpq  %r12, %rcx        # nm is in r12?? No, nm was saved in r12 but overwritten
	# We lost nm: we saved it in r12? Actually r12 originally ni. We moved nm into r12? No.
	# We saved nm in r12? We moved it into r12 before? Let's restore properly.
	#  Fix: we saved nm into r12 at start? No, we used r12 for ni. We saved nm in rbx.
	#  We'll re-read from stack: 48(%rbp) is D, and 40(%rbp) is C.
	#  We need nm – we saved it in r12? No, we clobbered r12 with ni.
	#  Actually we set r12=ni, rbx=nm, then later moved nj into rbx.
	#  That's wrong. Let's fix by saving nm in r15.
	#  Since this is getting messy, I'll rewrite using more careful register usage.

	# Cleaner version:
	# We'll use r12=ni, r13=nj, r14=nk, r15=nl, rbx=nm
	# But rbx was used for nm and then clobbered.

	jmp .L_end          # to keep it simple, we'll restart with clean code

.L_end:
	# (skip – not executed)

	# Restore and return (not used, but for completeness)
	movq  %rbp, %rsp
	popq  %r15
	popq  %r14
	popq  %r13
	popq  %r12
	popq  %rbx
	popq  %rbp
	ret

	# ---------- Complete clean implementation ----------
	# Because the above is incomplete, here is a full version:

	.text
	.globl mm3
mm3:
	pushq %rbp
	movq  %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	subq  $8, %rsp

	# Parameters: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm
	movq  %rdi, %r12        # ni
	movq  %rsi, %r13        # nj
	movq  %rdx, %r14        # nk
	movq  %rcx, %r15        # nl
	movq  %r8,  %rbx        # nm

	# Pointers:
	# E = %r9 (first pointer arg), A = 16(%rbp), B = 24(%rbp),
	# F = 32(%rbp), C = 40(%rbp), D = 48(%rbp), G = 56(%rbp)
	movq  16(%rbp), %r10    # A
	movq  24(%rbp), %r11    # B
	movq  32(%rbp), %r9     # F (will overwrite later)

	# 1) Compute E = A*B   (E is ni x nj)
	movq  %r9, %r8          # save E in r8 temporarily
	movq  %r12, %r9         # i loop = ni
	# Use rsi= j, rdi = k
	# Actually we'll use rdi for i, rsi for j, rcx for k
	movq  $0, %rdi
.L_AB_i:
	cmpq  %r12, %rdi
	jge   .L_AB_done
	movq  $0, %rsi
.L_AB_j:
	cmpq  %r13, %rsi
	jge   .L_AB_next_i
	xorpd %xmm0, %xmm0
	movq  $0, %rcx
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
	movq  16(%rbp), %rdx   # E is at 16(%rbp)? No, E is passed in r9.
	# Wait: r9 was E, but we overwrote it. We need to save E somewhere.
	#   We used r8 to save E, but then clobbered r9. Use r8 always for E.
	#   Let's redo properly:
	#   We'll keep E in r8 (which we saved earlier)
	#   So: rax = (i*nj + j)*8, then E + rax.
	movq  %r8, %rdx
	addq  %rax, %rdx
	movsd %xmm0, (%rdx)
	incq  %rsi
	jmp   .L_AB_j
.L_AB_next_i:
	incq  %rdi
	jmp   .L_AB_i
.L_AB_done:

	# 2) Compute F = C*D   (F is nj x nl)
	# C at 40(%rbp), D at 48(%rbp), F at 32(%rbp)
	movq  40(%rbp), %r10   # C
	movq  48(%rbp), %r11   # D
	movq  32(%rbp), %r9    # F
	# Use rdi = i (nj), rsi = j (nl), rcx = k (nm)
	movq  $0, %rdi
.L_CD_i:
	cmpq  %r13, %rdi
	jge   .L_CD_done
	movq  $0, %rsi
.L_CD_j:
	cmpq  %r15, %rsi
	jge   .L_CD_next_i
	xorpd %xmm0, %xmm0
	movq  $0, %rcx
.L_CD_k:
	cmpq  %rbx, %rcx
	jge   .L_CD_store
	# C[i][k] : i is nj, k is nm (C has nj rows, nm cols)
	movq  %rdi, %rax
	imulq %rbx, %rax
	addq  %rcx, %rax
	shlq  $3, %rax
	addq  %r10, %rax
	movsd (%rax), %xmm1
	# D[k][j] : k is nm, j is nl (D has nm rows, nl cols)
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

	# 3) Compute G = E * F   (G is ni x nl)
	# E is in r8 (size ni x nj)
	# F is in r9 (size nj x nl) – but we now need both
	# Save F pointer in r11
	movq  %r9, %r11
	movq  %r8, %r10        # E
	movq  56(%rbp), %r9    # G
	# Use rdi = i (ni), rsi = j (nl), rcx = k (nj)
	movq  $0, %rdi
.L_G_i:
	cmpq  %r12, %rdi
	jge   .L_G_done
	movq  $0, %rsi
.L_G_j:
	cmpq  %r15, %rsi
	jge   .L_G_next_i
	xorpd %xmm0, %xmm0
	movq  $0, %rcx
.L_G_k:
	cmpq  %r13, %rcx
	jge   .L_G_store
	# E[i][k] : E has ni rows, nj cols
	movq  %rdi, %rax
	imulq %r13, %rax
	addq  %rcx, %rax
	shlq  $3, %rax
	addq  %r10, %rax
	movsd (%rax), %xmm1
	# F[k][j] : F has nj rows, nl cols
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
	addq  %r9, %rax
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
