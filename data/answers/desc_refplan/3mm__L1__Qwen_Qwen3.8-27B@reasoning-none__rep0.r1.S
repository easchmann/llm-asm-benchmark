	.file	"mm3.S"
	.text
	.globl	mm3
	.type	mm3, @function

mm3:
	# Push callee-saved registers
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Arguments:
	# rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
	# Stack: A at 24(%rsp), B at 32(%rsp), F at 40(%rsp), C at 48(%rsp), D at 56(%rsp), G at 64(%rsp)

	# Save pointers to matrix bases
	movq	24(%rsp), %r10		# A
	movq	32(%rsp), %r11		# B
	movq	40(%rsp), %r12		# F
	movq	48(%rsp), %r13		# C
	movq	56(%rsp), %r14		# D
	movq	64(%rsp), %r15		# G

	# ============================================================
	# Product 1: E = A * B  (E: ni x nj, A: ni x nk, B: nk x nj)
	# ============================================================
	movq	%rdi, %rax		# rax = i
	cmpq	$0, %rdi
	je	.Ldone_e

.Le_i_loop:
	# Compute E row i pointer: E + i * nj * 8
	movq	%rsi, %r18		# nj
	imulq	%rax, %r18		# i * nj
	shlq	$3, %r18		# i * nj * 8
	leaq	(%r9,%r18), %r16	# r16 = E row i

	# Zero E row i
	movq	%rsi, %r19		# nj
	vpxor	%ymm0, %ymm0, %ymm0
	movq	%r19, %r20
	sarq	$2, %r20		# nj/4
	movq	%r16, %r21		# r21 = zero pointer
	jmp	.Lcheck_zero_vec_e
.Lzero_vec_e:
	vmovups	%ymm0, (%r21)
	addq	$32, %r21
	decq	%r20
	jne	.Lzero_vec_e
.Lcheck_zero_vec_e:
	cmpq	$0, %r20
	jne	.Lzero_vec_e
	movq	%rsi, %r20
	andq	$3, %r20		# nj % 4
	cmpq	$0, %r20
	je	.Lzero_scalar_e_done
.Lzero_scalar_e:
	vmovsd	%ymm0, (%r21)
	addq	$8, %r21
	decq	%r20
	jne	.Lzero_scalar_e
.Lzero_scalar_e_done:

	# Compute A row i pointer
	movq	%rdx, %r19		# nk
	imulq	%rax, %r19		# i * nk
	shlq	$3, %r19
	leaq	(%r10,%r19), %r21	# r21 = A row i

	# k loop: for k = 0 to nk-1
	movq	%rdx, %rcx		# rcx = k
	jmp	.Lcheck_k_loop_e
.Le_k_loop:
	# Broadcast A[i][k]
	vbroadcastsd	(%r21), %ymm0
	addq	$8, %r21

	# Compute B row k pointer: B + k * nj * 8
	movq	%rsi, %r19		# nj
	movq	%rcx, %r20		# k (current value before increment, but we're in loop so rcx is current k)
	# Wait, we need to be careful. Let me use a different approach.
	# Actually, let's use r13 for B row pointer base
	# B row k = B + k * nj * 8
	movq	%rsi, %r19
	imulq	%rcx, %r19
	shlq	$3, %r19
	leaq	(%r11,%r19), %r22	# r22 = B row k

	# E row i pointer (r16)
	# Vector part: process 4 columns at a time
	movq	%rsi, %r23		# nj
	sarq	$2, %r23		# nj/4
	cmpq	$0, %r23
	je	.Le_vec_done
	movq	%r22, %r24		# r24 = B row k pointer
	movq	%r16, %r25		# r25 = E row i pointer
	jmp	.Lcheck_vec_loop_e
.Le_vec_loop:
	vmovups	(%r24), %ymm1
	vmulps	%ymm0, %ymm1, %ymm1
	vaddps	(%r25), %ymm1, %ymm1
	vmovups	%ymm1, (%r25)
	addq	$32, %r24
	addq	$32, %r25
	decq	%r23
	jne	.Le_vec_loop
.Le_vec_done:
	cmpq	$0, %r23
	jne	.Le_vec_loop

	# Scalar tail
	movq	%rsi, %r23
	andq	$3, %r23
	cmpq	$0, %r23
	je	.Le_scalar_done
	# r24 should point to the start of the scalar tail
	# We need to recompute: B row k + (nj/4)*32
	movq	%rsi, %r24
	sarq	$2, %r24
	shlq	$5, %r24		# (nj/4) * 32
	addq	%r24, %r22		# r22 = B row k + scalar tail offset
	# E row i + scalar tail offset
	addq	%r24, %r16		# r16 = E row i + scalar tail offset
	jmp	.Lcheck_scalar_loop_e
.Le_scalar_loop:
	vmovsd	(%r22), %ymm1
	vmulsd	%ymm0, %ymm1, %ymm1
	vaddsd	(%r16), %ymm1, %ymm1
	vmovsd	%ymm1, (%r16)
	addq	$8, %r22
	addq	$8, %r16
	decq	%r23
	jne	.Le_scalar_loop
.Le_scalar_done:
	cmpq	$0, %r23
	jne	.Le_scalar_loop

.Lcheck_k_loop_e:
	cmpq	$0, %rcx
	jle	.Le_k_done
	decq	%rcx
	jmp	.Le_k_loop
.Le_k_done:

	incq	%rax
	cmpq	%rdi, %rax
	jne	.Le_i_loop

.Ldone_e:
	# ============================================================
	# Product 2: F = C * D  (F: nj x nl, C: nj x nm, D: nm x nl)
	# ============================================================
	movq	%rsi, %rax		# rax = i
	cmpq	$0, %rsi
	je	.Ldone_f

.Lf_i_loop:
	# Compute F row i pointer: F + i * nl * 8
	movq	%rcx, %r18		# nl
	imulq	%rax, %r18		# i * nl
	shlq	$3, %r18		# i * nl * 8
	leaq	(%r12,%r18), %r16	# r16 = F row i

	# Zero F row i
	movq	%rcx, %r19		# nl
	vpxor	%ymm0, %ymm0, %ymm0
	movq	%r19, %r20
	sarq	$2, %r20		# nl/4
	movq	%r16, %r21		# r21 = zero pointer
	jmp	.Lcheck_zero_vec_f
.Lzero_vec_f:
	vmovups	%ymm0, (%r21)
	addq	$32, %r21
	decq	%r20
	jne	.Lzero_vec_f
.Lcheck_zero_vec_f:
	cmpq	$0, %r20
	jne	.Lzero_vec_f
	movq	%rcx, %r20
	andq	$3, %r20		# nl % 4
	cmpq	$0, %r20
	je	.Lzero_scalar_f_done
.Lzero_scalar_f:
	vmovsd	%ymm0, (%r21)
	addq	$8, %r21
	decq	%r20
	jne	.Lzero_scalar_f
.Lzero_scalar_f_done:

	# Compute C row i pointer
	movq	%r8, %r19		# nm
	imulq	%rax, %r19		# i * nm
	shlq	$3, %r19
	leaq	(%r13,%r19), %r21	# r21 = C row i

	# k loop: for k = 0 to nm-1
	movq	%r8, %rcx		# rcx = k
	jmp	.Lcheck_k_loop_f
.Lf_k_loop:
	# Broadcast C[i][k]
	vbroadcastsd	(%r21), %ymm0
	addq	$8, %r21

	# Compute D row k pointer: D + k * nl * 8
	movq	%rcx, %r19		# nl
	imulq	%rcx, %r19		# k * nl
	shlq	$3, %r19
	leaq	(%r14,%r19), %r22	# r22 = D row k

	# F row i pointer (r16)
	# Vector part: process 4 columns at a time
	movq	%rcx, %r23		# nl
	sarq	$2, %r23		# nl/4
	cmpq	$0, %r23
	je	.Lf_vec_done
	movq	%r22, %r24		# r24 = D row k pointer
	movq	%r16, %r25		# r25 = F row i pointer
	jmp	.Lcheck_vec_loop_f
.Lf_vec_loop:
	vmovups	(%r24), %ymm1
	vmulps	%ymm0, %ymm1, %ymm1
	vaddps	(%r25), %ymm1, %ymm1
	vmovups	%ymm1, (%r25)
	addq	$32, %r24
	addq	$32, %r25
	decq	%r23
	jne	.Lf_vec_loop
.Lf_vec_done:
	cmpq	$0, %r23
	jne	.Lf_vec_loop

	# Scalar tail
	movq	%rcx, %r23
	andq	$3, %r23
	cmpq	$0, %r23
	je	.Lf_scalar_done
	# r24 should point to the start of the scalar tail
	movq	%rcx, %r24
	sarq	$2, %r24
	shlq	$5, %r24		# (nl/4) * 32
	addq	%r24, %r22		# r22 = D row k + scalar tail offset
	addq	%r24, %r16		# r16 = F row i + scalar tail offset
	jmp	.Lcheck_scalar_loop_f
.Lf_scalar_loop:
	vmovsd	(%r22), %ymm1
	vmulsd	%ymm0, %ymm1, %ymm1
	vaddsd	(%r16), %ymm1, %ymm1
	vmovsd	%ymm1, (%r16)
	addq	$8, %r22
	addq	$8, %r16
	decq	%r23
	jne	.Lf_scalar_loop
.Lf_scalar_done:
	cmpq	$0, %r23
	jne	.Lf_scalar_loop

.Lcheck_k_loop_f:
	cmpq	$0, %rcx
	jle	.Lf_k_done
	decq	%rcx
	jmp	.Lf_k_loop
.Lf_k_done:

	incq	%rax
	cmpq	%rsi, %rax
	jne	.Lf_i_loop

.Ldone_f:
	# ============================================================
	# Product 3: G = E * F  (G: ni x nl, E: ni x nj, F: nj x nl)
	# ============================================================
	movq	%rdi, %rax		# rax = i
	cmpq	$0, %rdi
	je	.Ldone_g

.Lg_i_loop:
	# Compute G row i pointer: G + i * nl * 8
	movq	%rcx, %r18		# nl
	imulq	%rax, %r18		# i * nl
	shlq	$3, %r18		# i * nl * 8
	leaq	(%r15,%r18), %r16	# r16 = G row i

	# Zero G row i
	movq	%rcx, %r19		# nl
	vpxor	%ymm0, %ymm0, %ymm0
	movq	%r19, %r20
	sarq	$2, %r20		# nl/4
	movq	%r16, %r21		# r21 = zero pointer
	jmp	.Lcheck_zero_vec_g
.Lzero_vec_g:
	vmovups	%ymm0, (%r21)
	addq	$32, %r21
	decq	%r20
	jne	.Lzero_vec_g
.Lcheck_zero_vec_g:
	cmpq	$0, %r20
	jne	.Lzero_vec_g
	movq	%rcx, %r20
	andq	$3, %r20		# nl % 4
	cmpq	$0, %r20
	je	.Lzero_scalar_g_done
.Lzero_scalar_g:
	vmovsd	%ymm0, (%r21)
	addq	$8, %r21
	decq	%r20
	jne	.Lzero_scalar_g
.Lzero_scalar_g_done:

	# Compute E row i pointer
	movq	%rsi, %r19		# nj
	imulq	%rax, %r19		# i * nj
	shlq	$3, %r19
	leaq	(%r9,%r19), %r21	# r21 = E row i

	# k loop: for k = 0 to nj-1
	movq	%rsi, %rcx		# rcx = k
	jmp	.Lcheck_k_loop_g
.Lg_k_loop:
	# Broadcast E[i][k]
	vbroadcastsd	(%r21), %ymm0
	addq	$8, %r21

	# Compute F row k pointer: F + k * nl * 8
	movq	%rcx, %r19		# nl
	imulq	%rcx, %r19		# k * nl
	shlq	$3, %r19
	leaq	(%r12,%r19), %r22	# r22 = F row k

	# G row i pointer (r16)
	# Vector part: process 4 columns at a time
	movq	%rcx, %r23		# nl
	sarq	$2, %r23		# nl/4
	cmpq	$0, %r23
	je	.Lg_vec_done
	movq	%r22, %r24		# r24 = F row k pointer
	movq	%r16, %r25		# r25 = G row i pointer
	jmp	.Lcheck_vec_loop_g
.Lg_vec_loop:
	vmovups	(%r24), %ymm1
	vmulps	%ymm0, %ymm1, %ymm1
	vaddps	(%r25), %ymm1, %ymm1
	vmovups	%ymm1, (%r25)
	addq	$32, %r24
	addq	$32, %r25
	decq	%r23
	jne	.Lg_vec_loop
.Lg_vec_done:
	cmpq	$0, %r23
	jne	.Lg_vec_loop

	# Scalar tail
	movq	%rcx, %r23
	andq	$3, %r23
	cmpq	$0, %r23
	je	.Lg_scalar_done
	# r24 should point to the start of the scalar tail
	movq	%rcx, %r24
	sarq	$2, %r24
	shlq	$5, %r24		# (nl/4) * 32
	addq	%r24, %r22		# r22 = F row k + scalar tail offset
	addq	%r24, %r16		# r16 = G row i + scalar tail offset
	jmp	.Lcheck_scalar_loop_g
.Lg_scalar_loop:
	vmovsd	(%r22), %ymm1
	vmulsd	%ymm0, %ymm1, %ymm1
	vaddsd	(%r16), %ymm1, %ymm1
	vmovsd	%ymm1, (%r16)
	addq	$8, %r22
	addq	$8, %r16
	decq	%r23
	jne	.Lg_scalar_loop
.Lg_scalar_done:
	cmpq	$0, %r23
	jne	.Lg_scalar_loop

.Lcheck_k_loop_g:
	cmpq	$0, %rcx
	jle	.Lg_k_done
	decq	%rcx
	jmp	.Lg_k_loop
.Lg_k_done:

	incq	%rax
	cmpq	%rdi, %rax
	jne	.Lg_i_loop

.Ldone_g:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	mm3, .-mm3
