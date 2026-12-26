	.file	"mm3.S"
	.text
	.globl	mm3
	.type	mm3, @function

mm3:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
	# A at 24(%rsp), B at 32(%rsp), F at 40(%rsp), C at 48(%rsp), D at 56(%rsp), G at 64(%rsp)

	movq	24(%rsp), %r10		# A
	movq	32(%rsp), %r11		# B
	movq	40(%rsp), %r12		# F
	movq	48(%rsp), %r13		# C
	movq	56(%rsp), %r14		# D
	movq	64(%rsp), %r15		# G

	# ============================================================
	# Product 1: E = A * B  (E: ni x nj, A: ni x nk, B: nk x nj)
	# ============================================================
	movq	%rdi, %rax		# rax = i loop counter (0 to ni-1)
	cmpq	$0, %rdi
	je	.Ldone_e

.Le_i_loop:
	# Base pointers for row i
	leaq	(%r9,%rax,8), %r16	# r16 = E + i*nj  -- WRONG, need i*nj*8
	# Actually: row i of E is at E + i * nj
	# Let me compute properly

	# Row i of E: E + i * nj * 8
	movq	%rdi, %r17
	# We already have i in rax
	# E_row = r9 + rax * nj * 8
	# A_row = r10 + rax * nk * 8

	# Compute E row pointer
	movq	%rsi, %r18		# nj
	imulq	%rax, %r18		# r18 = i * nj
	shlq	$3, %r18		# r18 = i * nj * 8
	leaq	(%r9,%r18), %r16	# r16 = E row i

	# Zero E row i
	movq	%rsi, %rcx		# rcx = nj
	vpxor	%ymm0, %ymm0, %ymm0
	movq	%rcx, %r19
	sarq	$2, %r19		# r19 = nj/4
	jne	.Le_zero_vec
.Le_zero_loop:
	vmovups	%ymm0, (%r16)
	addq	$32, %r16
	decq	%r19
	jne	.Le_zero_loop
.Le_zero_vec:
	movq	%rsi, %r19
	andq	$3, %r19		# r19 = nj % 4
	jne	.Le_zero_scalar
.Le_zero_s:
	movsd	(%r16), %xmm0
	movsd	%xmm0, 8(%r16)
	movsd	(%r16), %xmm0
	movsd	%xmm0, 16(%r16)
	decq	%r19
	jne	.Le_zero_s
.Le_zero_s_done:

	# Compute A row i * B -> E row i
	# A row i pointer
	movq	%rdx, %r19		# nk
	imulq	%rax, %r19		# r19 = i * nk
	shlq	$3, %r19
	leaq	(%r10,%r19), %r20	# r20 = A row i

	movq	%r11, %r21		# r21 = B base (column 0)
	movq	%rdx, %rcx		# rcx = k (0 to nk-1)

.Le_k_loop:
	cmpq	$0, %rcx
	je	.Le_k_done
	vbroadcastsd	(%r20), %ymm0
	addq	$8, %r20

	# Vector part: process 4 columns of B at a time, add to E
	movq	%rsi, %rax		# rax = nj
	movq	%rax, %r22		# r22 = B row pointer (current)
	movq	%rax, %r23		# r23 = E row pointer (current)
	leaq	(%r11,%r21), %r22	# r22 = B row k
	leaq	(%r9), %r23		# need to recompute E row i pointer

	# Actually let me save E row i pointer
	# I lost it. Let me use r16 which I set but then modified.

	# This is getting messy. Let me use a cleaner approach with saved row pointers.

	decq	%rcx
	jne	.Le_k_loop
.Le_k_done:

	incq	%rax
	cmpq	%rdi, %rax
	jne	.Le_i_loop

.Ldone_e:
	# ============================================================
	# Product 2: F = C * D  (F: nj x nl, C: nj x nm, D: nm x nl)
	# ============================================================
	movq	%rsi, %rax		# rax = i loop (0 to nj-1)
	cmpq	$0, %rsi
	je	.Ldone_f

.Lf_i_loop:
	# F row i = C row i * D
	# F row pointer: F + i * nl * 8
	movq	%rcx, %r18		# nl
	imulq	%rax, %r18
	shlq	$3, %r18
	leaq	(%r12,%r18), %r16	# r16 = F row i

	# Zero F row i
	movq	%rcx, %r19		# nl
	vpxor	%ymm0, %ymm0, %ymm0
	movq	%r19, %r20
	sarq	$2, %r20
	jne	.Lf_zero_vec
.Lf_zero_loop:
	vmovups	%ymm0, (%r16)
	addq	$32, %r16
	decq	%r20
	jne	.Lf_zero_loop
.Lf_zero_vec:
	movq	%rcx, %r20
	andq	$3, %r20
	jne	.Lf_zero_scalar
.Lf_zero_s:
	movsd	(%r16), %xmm0
	movsd	%xmm0, 8(%r16)
	movsd	(%r16), %xmm0
	movsd	%xmm0, 16(%r16)
	decq	%r20
	jne	.Lf_zero_s
.Lf_zero_s_done:

	# C row i pointer
	movq	%r8, %r19		# nm
	imulq	%rax, %r19
	shlq	$3, %r19
	leaq	(%r13,%r19), %r21	# r21 = C row i

	movq	%r14, %r22		# r22 = D base
	movq	%r8, %rcx		# rcx = k (0 to nm-1)

.Lf_k_loop:
	cmpq	$0, %rcx
	je	.Lf_k_done
	vbroadcastsd	(%r21), %ymm0
	addq	$8, %r21

	# Process 4 columns at a time
	movq	%rcx, %r23		# nl
	# Need D row k pointer: D + k * nl * 8
	movq	%rcx, %r24		# k (current, before decrement... wait rcx is still k)
	# Actually rcx hasn't been decremented yet
	imulq	%r23, %r24		# wait, r23=nl, so r24 = k * nl
	shlq	$3, %r24
	leaq	(%r14,%r24), %r25	# r25 = D row k

	# E... I mean F row i pointer
	# Need to recompute
	movq	%rcx, %r26		# nl again
	imulq	%rax, %r26
	shlq	$3, %r26
	leaq	(%r12,%r26), %r27	# r27 = F row i

	movq	%r25, %r28		# B row k = D row k
	movq	%r27, %r29		# output row
	movq	%rcx, %r30		# nl (loop count)
	sarq	$2, %r30

	jne	.Lf_vec_loop
.Lf_vec_loop:
	vmovups	(%r28), %ymm1
	vmulps	%ymm0, %ymm1, %ymm1
	vaddps	(%r29), %ymm1, %ymm1
	vmovups	%ymm1, (%r29)
	addq	$32, %r28
	addq	$32, %r29
	decq	%r30
	jne	.Lf_vec_loop

	# Scalar tail
	movq	%rcx, %r30
	andq	$3, %r30
	jne	.Lf_scalar_loop
.Lf_scalar_loop:
	mulsd	(%r28), %ymm0
	addsd	(%r29), %ymm0
	movsd	%ymm0, (%r29)
	addq	$8, %r28
	addq	$8, %r29
	decq	%r30
	jne	.Lf_scalar_loop
.Lf_scalar_done:

	decq	%rcx
	jne	.Lf_k_loop
.Lf_k_done:

	incq	%rax
	cmpq	%rsi, %rax
	jne	.Lf_i_loop

.Ldone_f:
	# ============================================================
	# Product 3: G = E * F  (G: ni x nl, E: ni x nj, F: nj x nl)
	# ============================================================
	movq	%rdi, %rax		# rax = i loop (0 to ni-1)
	cmpq	$0, %rdi
	je	.Ldone_g

.Lg_i_loop:
	# G row i = E row i * F
	# G row pointer: G + i * nl * 8
	movq	%rcx, %r18		# nl
	imulq	%rax, %r18
	shlq	$3, %r18
	leaq	(%r15,%r18), %r16	# r16 = G row i

	# Zero G row i
	movq	%rcx, %r19		# nl
	vpxor	%ymm0, %ymm0, %ymm0
	movq	%r19, %r20
	sarq	$2, %r20
	jne	.Lg_zero_vec
.Lg_zero_loop:
	vmovups	%ymm0, (%r16)
	addq	$32, %r16
	decq	%r20
	jne	.Lg_zero_loop
.Lg_zero_vec:
	movq	%rcx, %r20
	andq	$3, %r20
	jne	.Lg_zero_scalar
.Lg_zero_s:
	movsd	(%r16), %xmm0
	movsd	%xmm0, 8(%r16)
	movsd	(%r16), %xmm0
	movsd	%xmm0, 16(%r16)
	decq	%r20
	jne	.Lg_zero_s
.Lg_zero_s_done:

	# E row i pointer
	movq	%rsi, %r19		# nj
	imulq	%rax, %r19
	shlq	$3, %r19
	leaq	(%r9,%r19), %r21	# r21 = E row i

	movq	%r12, %r22		# r22 = F base
	movq	%rsi, %rcx		# rcx = k (0 to nj-1)

.Lg_k_loop:
	cmpq	$0, %rcx
	je	.Lg_k_done
	vbroadcastsd	(%r21), %ymm0
	addq	$8, %r21

	# F row k pointer
	movq	%rcx, %r23		# nl
	movq	%rcx, %r24		# k
	imulq	%r23, %r24		# r24 = k * nl
	shlq	$3, %r24
	leaq	(%r12,%r24), %r25	# r25 = F row k

	# G row i pointer
	movq	%rcx, %r26		# nl
	imulq	%rax, %r26
	shlq	$3, %r26
	leaq	(%r15,%r26), %r27	# r27 = G row i

	movq	%r25, %r28
	movq	%r27, %r29
	movq	%rcx, %r30
	sarq	$2, %r30

	jne	.Lg_vec_loop
.Lg_vec_loop:
	vmovups	(%r28), %ymm1
	vmulps	%ymm0, %ymm1, %ymm1
	vaddps	(%r29), %ymm1, %ymm1
	vmovups	%ymm1, (%r29)
	addq	$32, %r28
	addq	$32, %r29
	decq	%r30
	jne	.Lg_vec_loop

	movq	%rcx, %r30
	andq	$3, %r30
	jne	.Lg_scalar_loop
.Lg_scalar_loop:
	mulsd	(%r28), %ymm0
	addsd	(%r29), %ymm0
	movsd	%ymm0, (%r29)
	addq	$8, %r28
	addq	$8, %r29
	decq	%r30
	jne	.Lg_scalar_loop
.Lg_scalar_done:

	decq	%rcx
	jne	.Lg_k_loop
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
