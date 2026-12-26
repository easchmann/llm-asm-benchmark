	.file	"mm2.s"
	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11

	# At this point stack layout (relative to rsp):
	#  8(%rsp)  = r11 (C)
	# 16(%rsp)  = r10 (B)
	# 24(%rsp)  = D (from stack arg)
	# 32(%rsp)  = C (from stack arg) - overwritten
	# 40(%rsp)  = B (from stack arg) - overwritten
	# Wait, let's reload B, C, D from original stack positions after pushes.
	# Original stack args before pushes:
	# [rsp+0]  = return addr (after push? no, before function entry)
	# Actually, at function entry:
	# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A
	# stack: [rsp+0]=B? No.
	# SysV for 8+ args:
	# 1: rdi (ni)
	# 2: rsi (nj)
	# 3: rdx (nk)
	# 4: rcx (nl)
	# 5: r8  (alpha) - float, in xmm0? No, alpha is 6th arg?
	# Let's recount args:
	# 1. ni  -> rdi
	# 2. nj  -> rsi
	# 3. nk  -> rdx
	# 4. nl  -> rcx
	# 5. alpha -> xmm0
	# 6. beta  -> xmm1
	# 7. tmp   -> r8
	# 8. A     -> r9
	# 9. B     -> stack [rsp+0] (at entry)
	# 10. C    -> stack [rsp+8]
	# 11. D    -> stack [rsp+16]

	# We pushed 8 registers (rbx, rbp, r12, r13, r14, r15, r10, r11).
	# So current rsp is 64 bytes lower than at entry.
	# B is at entry rsp + 0 = current rsp + 64
	# C is at entry rsp + 8 = current rsp + 72
	# D is at entry rsp + 16 = current rsp + 80

	movq	64(%rsp), %r10   # B
	movq	72(%rsp), %r11   # C
	movq	80(%rsp), %r12   # D

	# Save alpha, beta
	movsd	%xmm0, -8(%rsp)  # Save alpha on stack to be safe? Or use xmm register.
	movsd	%xmm1, -16(%rsp) # Save beta on stack.
	# Let's use xmm0 for alpha and xmm1 for beta directly, but we might clobber them.
	# Better to save in xmm registers we don't use much or use the saved stack values.
	# Let's use xmm10 and xmm11 for alpha and beta to be safe and fast.
	movsd	%xmm0, %xmm10
	movsd	%xmm1, %xmm11

	# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A
	# r10=B, r11=C, r12=D

	# Phase 1: tmp = alpha * A * B
	movq	$0, %rbx          # i
.Lp1_i:
	cmpq	%rdi, %rbx
	jge	.Lp1_done
	# r13 = &tmp[i] = tmp + i * nj * 8
	movq	%rbx, %r13
	imulq	%rsi, %r13       # i * nj
	shlq	$3, %r13          # * 8
	addq	%r8, %r13         # + tmp

	# r14 = &A[i] = A + i * nk * 8
	movq	%rbx, %r14
	imulq	%rdx, %r14       # i * nk
	shlq	$3, %r14          # * 8
	addq	%r9, %r14         # + A

	# Zero tmp[i] row (nj elements)
	# Vector part: nj & ~3
	movq	%rsi, %rax
	andq	$-4, %rax
	shrq	$2, %rax           # rax = nj / 4 (truncated)
	movq	%rax, %r15         # loop counter for vectors
	movq	%r13, %r10         # pointer to tmp[i]
	vpxor	%ymm0, %ymm0
.Lp1_zv:
	testq	%r15, %r15
	jz	.Lp1_zs
	vmovupd	%ymm0, (%r10)
	addq	$32, %r10
	decq	%r15
	jmp	.Lp1_zv
.Lp1_zs:
	# Scalar tail: nj % 4
	movq	%rsi, %rax
	andq	$3, %rax
	movq	%rax, %r15
.Lp1_zsl:
	testq	%r15, %r15
	jz	.Lp1_zd
	movsd	$(0.0), (%r10)
	addq	$8, %r10
	decq	%r15
	jmp	.Lp1_zsl
.Lp1_zd:

	# k loop
	movq	$0, %rbp           # k
.Lp1_k:
	cmpq	%rdx, %rbp
	jge	.Lp1_kd

	# s = alpha * A[i][k]
	movq	%rbp, %rax
	shlq	$3, %rax
	addq	%r14, %rax         # &A[i][k]
	movsd	(%rax), %xmm0
	vmulsd	%xmm10, %xmm0   # s = alpha * A[i][k]
	vbroadcastsd	%xmm0, %ymm0  # ymm0 = s

	# B[k] row = B + k * nj * 8
	movq	%rbp, %rax
	imulq	%rsi, %rax       # k * nj
	shlq	$3, %rax          # * 8
	addq	%r10, %rax       # + B  (Note: r10 was used as tmp ptr, but we reloaded r10=B above? No, r10 was B from stack, but then used as ptr. We need to be careful.)
	# Let's reload B pointer to a temporary register r14? No, r14 is A row.
	# Let's use r14 for B row pointer in inner loop? No, r14 is A row.
	# Let's use r15? No, r15 is counter.
	# Let's just compute B row address and use it directly or store in a temp.
	# We have r10=B (saved). Let's use r10 for B base, but we need B[k].
	# Let's compute B[k] into r14? No, r14 is A[i].
	# Let's use r14 for B[k] pointer in this loop, since we don't need A[i] base anymore?
	# Actually, we need A[i][k] only for this k. We don't need r14 (A[i]) base for next k if we increment?
	# No, the plan said r14 points at row i of A. But in the inner k loop, we only access A[i][k].
	# So we can reuse r14 for B[k] pointer.
	movq	%rbp, %rax
	imulq	%rsi, %rax       # k * nj
	shlq	$3, %rax
	addq	%r10, %rax       # r10 is B
	movq	%rax, %r14       # r14 = &B[k]

	# j loop: tmp[i][j] += s * B[k][j]
	# Vector part
	movq	%rsi, %rax
	andq	$-4, %rax
	shrq	$2, %rax
	movq	%rax, %r15
	movq	%r13, %r10       # r10 = &tmp[i] (current tmp row)
	movq	%r14, %r11       # r11 = &B[k] (current B row) -- wait, r11 is C. Let's use r14 for B row, and another reg.
	# We have r13=tmp[i], r14=B[k]. Let's use r14 for B row, and r13 for tmp row.
	# We need to iterate j.
	# r15 = vector count
.Lp1_jv:
	testq	%r15, %r15
	jz	.Lp1_js
	vmovupd	(%r14), %ymm1   # ymm1 = B[k][j..j+3]
	vmulpd	%ymm0, %ymm1     # ymm1 = s * B[k][j..j+3]
	vmovupd	(%r13), %ymm2   # ymm2 = tmp[i][j..j+3]
	vaddpd	%ymm1, %ymm2     # ymm2 += ...
	vmovupd	%ymm2, (%r13)   # store back
	addq	$32, %r13
	addq	$32, %r14
	decq	%r15
	jmp	.Lp1_jv
.Lp1_js:
	# Scalar tail
	movq	%rsi, %rax
	andq	$3, %rax
	movq	%rax, %r15
.Lp1_jsl:
	testq	%r15, %r15
	jz	.Lp1_jd
	movsd	(%r14), %xmm1
	vmulsd	%xmm0, %xmm1   # s * B[k][j]
	movsd	(%r13), %xmm2
	vaddsd	%xmm1, %xmm2
	movsd	%xmm2, (%r13)
	addq	$8, %r13
	addq	$8, %r14
	decq	%r15
	jmp	.Lp1_jsl
.Lp1_jd:
	incq	%rbp
	jmp	.Lp1_k
.Lp1_kd:
	incq	%rbx
	jmp	.Lp1_i
.Lp1_done:

	# Phase 2: D = beta * D + tmp * C
	movq	$0, %rbx          # i
.Lp2_i:
	cmpq	%rdi, %rbx
	jge	.Lp2_done
	# r13 = &tmp[i]
	movq	%rbx, %r13
	imulq	%rsi, %r13
	shlq	$3, %r13
	addq	%r8, %r13

	# r14 = &D[i]
	movq	%rbx, %r14
	imulq	%rcx, %r14       # i * nl
	shlq	$3, %r14
	addq	%r12, %r14        # + D

	# Scale D[i] by beta
	vbroadcastsd	%xmm11, %ymm0  # ymm0 = beta
	movq	%rcx, %rax
	andq	$-4, %rax
	shrq	$2, %rax
	movq	%rax, %r15
	movq	%r14, %r10       # r10 = &D[i]
.Lp2_sv:
	testq	%r15, %r15
	jz	.Lp2_ss
	vmovupd	(%r10), %ymm1
	vmulpd	%ymm0, %ymm1
	vmovupd	%ymm1, (%r10)
	addq	$32, %r10
	decq	%r15
	jmp	.Lp2_sv
.Lp2_ss:
	movq	%rcx, %rax
	andq	$3, %rax
	movq	%rax, %r15
.Lp2_ssl:
	testq	%r15, %r15
	jz	.Lp2_sd
	movsd	(%r10), %xmm1
	vmulsd	%xmm11, %xmm1
	movsd	%xmm1, (%r10)
	addq	$8, %r10
	decq	%r15
	jmp	.Lp2_ssl
.Lp2_sd:

	# j loop: D[i][l] += tmp[i][j] * C[j][l]
	movq	$0, %rbp          # j
.Lp2_j:
	cmpq	%rsi, %rbp
	jge	.Lp2_jd

	# t = tmp[i][j]
	movq	%rbp, %rax
	shlq	$3, %rax
	addq	%r13, %rax
	movsd	(%rax), %xmm0
	vbroadcastsd	%xmm0, %ymm0  # ymm0 = t

	# C[j] row = C + j * nl * 8
	movq	%rbp, %rax
	imulq	%rcx, %rax       # j * nl
	shlq	$3, %rax
	addq	%r11, %rax       # + C (r11 is C)
	movq	%rax, %r14       # r14 = &C[j]

	# l loop: D[i][l] += t * C[j][l]
	movq	%rcx, %rax
	andq	$-4, %rax
	shrq	$2, %rax
	movq	%rax, %r15
	movq	%r13, %r10       # Not needed, D row is r14? No, r14 is C row.
	# We need D row pointer. It was r14 before, but now r14 is C row.
	# Let's reload D row pointer.
	movq	%rbx, %r10
	imulq	%rcx, %r10
	shlq	$3, %r10
	addq	%r12, %r10       # r10 = &D[i]

	movq	%r14, %r11       # r11 = &C[j] (using r11 temporarily, it's C base but we have C base in r11? No, r11 is C base. Let's use a different reg.)
	# Let's use r14 for C row, r10 for D row.
.Lp2_lv:
	testq	%r15, %r15
	jz	.Lp2_ls
	vmovupd	(%r14), %ymm1   # ymm1 = C[j][l..l+3]
	vmulpd	%ymm0, %ymm1     # ymm1 = t * C[j][l..l+3]
	vmovupd	(%r10), %ymm2
	vaddpd	%ymm1, %ymm2
	vmovupd	%ymm2, (%r10)
	addq	$32, %r10
	addq	$32, %r14
	decq	%r15
	jmp	.Lp2_lv
.Lp2_ls:
	movq	%rcx, %rax
	andq	$3, %rax
	movq	%rax, %r15
.Lp2_lsl:
	testq	%r15, %r15
	jz	.Lp2_ld
	movsd	(%r14), %xmm1
	vmulsd	%xmm0, %xmm1
	movsd	(%r10), %xmm2
	vaddsd	%xmm1, %xmm2
	movsd	%xmm2, (%r10)
	addq	$8, %r10
	addq	$8, %r14
	decq	%r15
	jmp	.Lp2_lsl
.Lp2_ld:
	incq	%rbp
	jmp	.Lp2_j
.Lp2_jd:
	incq	%rbx
	jmp	.Lp2_i
.Lp2_done:

	vzeroupper
	popq	%r11
	popq	%r10
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size mm2, .-mm2
	.section .note.GNU-stack,"",@progbits
