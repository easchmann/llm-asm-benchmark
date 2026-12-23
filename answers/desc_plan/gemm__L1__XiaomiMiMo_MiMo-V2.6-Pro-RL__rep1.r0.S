	.text
	.globl	gemm
	.type	gemm, @function
	.p2align 4
gemm:
	# System V AMD64 entry:
	#   %rdi = ni, %rsi = nj, %rdx = nk
	#   %xmm0 = alpha, %xmm1 = beta
	#   %rcx = C, %r8 = A, %r9 = B
	#
	# A: ni x nk, B: nk x nj, C: ni x nj, all row-major.

	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13

	# broadcast alpha and beta into all 4 lanes
	vbroadcastsd	%xmm0, %ymm0
	vbroadcastsd	%xmm1, %ymm1

	# %rbp = byte stride of a row (C row and B row) = nj * 8
	movq	%rsi, %rbp
	shlq	$3, %rbp

	# %r12 = V = nj >> 2  (full 4-column vector chunks)
	movq	%rsi, %r12
	shrq	$2, %r12
	# %r13 = T = nj & 3   (scalar tail columns)
	movq	%rsi, %r13
	andq	$3, %r13

	movq	%rdx, %rbx		# %rbx = nk (k-loop count)
	movq	%rcx, %rsi		# %rsi = start of current C row
	movq	%r8, %rdx		# %rdx = running &A[i][k]
					# %r9  = B base (kept for the whole call)

	testq	%rdi, %rdi
	jz	.Lrow_done

.Lrow_loop:
	# ------------------------------------------------------------------
	# Pass A:  C[i][j] <- beta * C[i][j]   for j = 0 .. nj-1
	# ------------------------------------------------------------------
	movq	%rsi, %rcx		# walking pointer along the C row

	movq	%r12, %r11		# V vector chunks of 4 columns
	testq	%r11, %r11
	jz	.Lpa_tail
.Lpa_vec:
	vmovupd	(%rcx), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rcx)
	addq	$32, %rcx
	decq	%r11
	jnz	.Lpa_vec

.Lpa_tail:
	movq	%r13, %r11		# T remaining columns
	testq	%r11, %r11
	jz	.Lpa_scalar_done
.Lpa_scalar:
	vmovsd	(%rcx), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rcx)
	addq	$8, %rcx
	decq	%r11
	jnz	.Lpa_scalar
.Lpa_scalar_done:

	# ------------------------------------------------------------------
	# Pass B:  C[i][j] <- C[i][j] + alpha * A[i][k] * B[k][j]
	#          for k = 0 .. nk-1, j = 0 .. nj-1
	# ------------------------------------------------------------------
	movq	%r9, %r10		# %r10 = start of current B row
	movq	%rbx, %rax		# k-loop counter = nk
	testq	%rax, %rax
	jz	.Lpb_done

.Lk_loop:
	vmovsd	(%rdx), %xmm2		# A[i][k]
	vmulsd	%xmm0, %xmm2, %xmm2	# t = alpha * A[i][k]
	vbroadcastsd	%xmm2, %ymm4	# t in all 4 lanes

	movq	%rsi, %rcx		# C row start
	movq	%r10, %r8		# B row start

	movq	%r12, %r11
	testq	%r11, %r11
	jz	.Lpb_tail
.Lpb_vec:
	vmovupd	(%rcx), %ymm2		# C[i][j..]
	vmovupd	(%r8), %ymm3		# B[k][j..]
	vmulpd	%ymm4, %ymm3, %ymm3	# t * B[k][j..]
	vaddpd	%ymm3, %ymm2, %ymm2	# C + (t * B)
	vmovupd	%ymm2, (%rcx)
	addq	$32, %rcx
	addq	$32, %r8
	decq	%r11
	jnz	.Lpb_vec

.Lpb_tail:
	movq	%r13, %r11
	testq	%r11, %r11
	jz	.Lpb_kdone
.Lpb_scalar:
	vmovsd	(%rcx), %xmm2
	vmovsd	(%r8), %xmm3
	vmulsd	%xmm4, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%rcx)
	addq	$8, %rcx
	addq	$8, %r8
	decq	%r11
	jnz	.Lpb_scalar

.Lpb_kdone:
	addq	$8, %rdx		# next element of A row i
	addq	%rbp, %r10		# next row of B
	decq	%rax
	jnz	.Lk_loop

.Lpb_done:
	addq	%rbp, %rsi		# next row of C (and A pointer already moved)
	decq	%rdi
	jnz	.Lrow_loop

.Lrow_done:
	vzeroupper

	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	gemm, .-gemm

	.section .note.GNU-stack,"",@progbits
