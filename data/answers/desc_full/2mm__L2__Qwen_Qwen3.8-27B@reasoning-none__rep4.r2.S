	.text
	.globl mm2
	.type mm2, @function
	.code64
	.section .note.GNU-stack, "", @progbits

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# SysV x86-64 calling convention:
#   %rdi = ni
#   %rsi = nj
#   %rdx = nk
#   %rcx = nl
#   %r8  = tmp
#   %r9  = A
#   %xmm0 = alpha
#   %xmm1 = beta
#   Stack: B (at 8(%rsp)), C (at 16(%rsp)), D (at 24(%rsp))

mm2:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	push	%r11
	push	%r10

	# Save arguments to local stack variables
	# After 8 pushes (rbp + 7 regs), original rsp is at rbp + 8 + 7*8 = rbp + 64
	# B is at [rbp+64], C at [rbp+72], D at [rbp+80]

	mov	%rdi, -8(%rbp)		# ni
	mov	%rsi, -16(%rbp)	# nj
	mov	%rdx, -24(%rbp)	# nk
	mov	%rcx, -32(%rbp)	# nl
	mov	%r8, -40(%rbp)		# tmp
	mov	%r9, -48(%rbp)		# A
	mov	64(%rbp), -56(%rbp)	# B
	mov	72(%rbp), -64(%rbp)	# C
	mov	80(%rbp), -72(%rbp)	# D

	# Load into convenient registers
	mov	-8(%rbp), %r12		# ni
	mov	-16(%rbp), %r13	# nj
	mov	-24(%rbp), %r14	# nk
	mov	-32(%rbp), %r15	# nl
	mov	-40(%rbp), %r10	# tmp
	mov	-48(%rbp), %r11	# A
	mov	-56(%rbp), %rbx	# B
	mov	-64(%rbp), %r9	# C
	mov	-72(%rbp), %r8	# D

	# %xmm0 = alpha, %xmm1 = beta are already in registers

	# ============================================
	# Phase 1: tmp = alpha * A * B
	# tmp[i*nj + j] = alpha * sum_{k=0}^{nk-1} A[i*nk+k] * B[k*nj+j]
	# ============================================

	# i loop
	mov	$0, %ecx		# i
.Lphase1_i_start:
	cmp	%r12, %rcx
	je	.Lphase1_done

	# j loop
	mov	$0, %edx		# j
.Lphase1_j_start:
	cmp	%r13, %rdx
	je	.Lphase1_j_end

	# k loop: accumulate dot product
	xorpd	%xmm2, %xmm2	# sum = 0
	mov	$0, %eax		# k
.Lphase1_k_start:
	cmp	%r14, %rax
	je	.Lphase1_k_end

	# A[i*nk + k]
	mov	%rcx, %r15
	imul	%r14, %r15		# r15 = i * nk
	add	%rax, %r15		# r15 = i*nk + k
	movsd	(%r11,%r15,8), %xmm3	# xmm3 = A[i*nk+k]

	# B[k*nj + j]
	mov	%rax, %r15
	imul	%r13, %r15		# r15 = k * nj
	add	%rdx, %r15		# r15 = k*nj + j
	movsd	(%rbx,%r15,8), %xmm4	# xmm4 = B[k*nj+j]

	# sum += A * B
	mulsd	%xmm4, %xmm3
	addsd	%xmm3, %xmm2

	inc	%rax
	jmp	.Lphase1_k_start

.Lphase1_k_end:
	# tmp[i*nj + j] = alpha * sum
	movsd	%xmm0, %xmm3
	mulsd	%xmm2, %xmm3

	mov	%rcx, %r15
	imul	%r13, %r15		# r15 = i * nj
	add	%rdx, %r15		# r15 = i*nj + j
	movsd	%xmm3, (%r10,%r15,8)

	inc	%edx
	jmp	.Lphase1_j_start

.Lphase1_j_end:
	inc	%ecx
	jmp	.Lphase1_i_start

.Lphase1_done:
	# ============================================
	# Phase 2: D = beta * D + tmp * C
	# D[i*nl + l] = beta * D[i*nl + l] + sum_{j=0}^{nj-1} tmp[i*nj+j] * C[j*nl+l]
	# ============================================

	# i loop
	mov	$0, %ecx		# i
.Lphase2_i_start:
	cmp	%r12, %rcx
	je	.Lphase2_done

	# l loop
	mov	$0, %edx		# l
.Lphase2_l_start:
	cmp	%r15, %rdx
	je	.Lphase2_l_end

	# j loop: accumulate dot product
	xorpd	%xmm2, %xmm2	# sum = 0
	mov	$0, %eax		# j
.Lphase2_j_start:
	cmp	%r13, %rax
	je	.Lphase2_j_end

	# tmp[i*nj + j]
	mov	%rcx, %r15
	imul	%r13, %r15		# r15 = i * nj
	add	%rax, %r15		# r15 = i*nj + j
	movsd	(%r10,%r15,8), %xmm3	# xmm3 = tmp[i*nj+j]

	# C[j*nl + l]
	mov	%rax, %r15		# r15 = j
	mov	-32(%rbp), %rax	# rax = nl
	imul	%rax, %r15		# r15 = j * nl
	add	%rdx, %r15		# r15 = j*nl + l
	movsd	(%r9,%r15,8), %xmm4	# xmm4 = C[j*nl+l]

	# sum += tmp * C
	mulsd	%xmm4, %xmm3
	addsd	%xmm3, %xmm2

	inc	%eax
	jmp	.Lphase2_j_start

.Lphase2_j_end:
	# D[i*nl + l] = beta * D[i*nl + l] + sum
	# Compute beta * D[i*nl + l]
	mov	%rcx, %r15
	imul	%r15, %r15		# Wait, r15 = i, need i*nl
	# Let me redo:
	mov	%rcx, %rax
	mov	-32(%rbp), %r15	# r15 = nl
	imul	%r15, %rax		# rax = i * nl
	add	%rdx, %rax		# rax = i*nl + l
	movsd	(%r8,%rax,8), %xmm3	# xmm3 = D[i*nl + l]

	mulsd	%xmm1, %xmm3		# xmm3 = beta * D[i*nl + l]
	addsd	%xmm2, %xmm3		# xmm3 = beta * D[i*nl + l] + sum

	# Write back to D
	movsd	%xmm3, (%r8,%rax,8)

	inc	%edx
	jmp	.Lphase2_l_start

.Lphase2_l_end:
	inc	%ecx
	jmp	.Lphase2_i_start

.Lphase2_done:
	# Cleanup
	pop	%r10
	pop	%r11
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.size mm2, .-mm2
