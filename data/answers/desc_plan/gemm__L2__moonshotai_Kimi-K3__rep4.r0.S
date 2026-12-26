	.text
	.globl	gemm
	.type	gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# SysV args:  rdi=ni  rsi=nj  rdx=nk  xmm0=alpha  xmm1=beta
#             rcx=C   r8=A    r9=B
#
# Algorithm (row-AXPY form; all accesses contiguous across j):
#   for i in [0,ni):
#     C[i][:]  = beta * C[i][:]
#     for k in [0,nk):
#       C[i][:] += (alpha * A[i][k]) * B[k][:]
#
# Register allocation (after prologue):
#   r12 = ni          r13 = nj          r14 = nk
#   r15 = current C row pointer (advances by rsi per i)
#   rbx = current A row pointer (advances by rdx per i)
#   r9  = B base (never changes)
#   rsi = nj*8 (row stride of B and C, in bytes)
#   rdx = nk*8 (row stride of A, in bytes)
#   rdi = nj & -4 (vector bound, largest multiple of 4 <= nj)
#   ymm3 = alpha broadcast to 4 lanes
#   ymm4 = beta  broadcast to 4 lanes
#   r10 = i    r11 = k    rax = j (element index, used with scale 8)
#   rcx = current B row pointer (reset to r9 each i, advances by rsi per k)
#   ymm5 = alpha*A[i][k] broadcast (low lane xmm5 used by scalar tail)
#   ymm0/ymm1 (xmm0/xmm1) = scratch

gemm:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Rescue arguments into stable registers before reusing any.
	movq	%rdi, %r12		# r12 = ni
	movq	%rsi, %r13		# r13 = nj
	movq	%rdx, %r14		# r14 = nk
	movq	%rcx, %r15		# r15 = C (becomes row pointer)
	movq	%r8,  %rbx		# rbx = A (becomes row pointer)
					# r9 = B base, kept as-is

	# Precomputed loop invariants.
	leaq	0(,%r13,8), %rsi	# rsi = nj * 8
	leaq	0(,%r14,8), %rdx	# rdx = nk * 8
	movq	%r13, %rdi
	andq	$-4, %rdi		# rdi = nj & ~3 (vector bound)

	vbroadcastsd	%xmm0, %ymm3	# ymm3 = {alpha,alpha,alpha,alpha}
	vbroadcastsd	%xmm1, %ymm4	# ymm4 = {beta, beta, beta, beta}

	xorl	%r10d, %r10d		# i = 0

.Li_loop:
	cmpq	%r12, %r10
	jge	.Li_done

	# ---------------- pass 1: C[i][:] = beta * C[i][:] ----------------
	xorl	%eax, %eax		# j = 0
.Lp1_vec:
	cmpq	%rdi, %rax		# while j < nj&-4
	jge	.Lp1_tail
	vmovupd	(%r15,%rax,8), %ymm0
	vmulpd	%ymm4, %ymm0, %ymm0
	vmovupd	%ymm0, (%r15,%rax,8)
	addq	$4, %rax
	jmp	.Lp1_vec
.Lp1_tail:
	cmpq	%r13, %rax		# while j < nj
	jge	.Lp1_done
	vmovsd	(%r15,%rax,8), %xmm0
	vmulsd	%xmm4, %xmm0, %xmm0	# low lane of ymm4 = beta
	vmovsd	%xmm0, (%r15,%rax,8)
	incq	%rax
	jmp	.Lp1_tail
.Lp1_done:

	# ------------- pass 2: C[i][:] += alpha*A[i][k]*B[k][:] -----------
	xorl	%r11d, %r11d		# k = 0
	movq	%r9, %rcx		# rcx = current B row pointer
.Lk_loop:
	cmpq	%r14, %r11
	jge	.Lk_done

	vbroadcastsd	(%rbx,%r11,8), %ymm5	# ymm5 = A[i][k] x4
	vmulpd	%ymm3, %ymm5, %ymm5		# ymm5 = alpha*A[i][k] x4

	xorl	%eax, %eax		# j = 0
.Lp2_vec:
	cmpq	%rdi, %rax		# while j < nj&-4
	jge	.Lp2_tail
	vmovupd	(%rcx,%rax,8), %ymm0	# ymm0 = B[k][j..j+3]
	vmulpd	%ymm5, %ymm0, %ymm0	# ymm0 = alpha*A[i][k]*B[k][j..j+3]
	vmovupd	(%r15,%rax,8), %ymm1	# ymm1 = C[i][j..j+3]
	vaddpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%r15,%rax,8)
	addq	$4, %rax
	jmp	.Lp2_vec
.Lp2_tail:
	cmpq	%r13, %rax		# while j < nj
	jge	.Lp2_done
	vmovsd	(%rcx,%rax,8), %xmm0
	vmulsd	%xmm5, %xmm0, %xmm0	# low lane of ymm5 = alpha*A[i][k]
	vmovsd	(%r15,%rax,8), %xmm1
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r15,%rax,8)
	incq	%rax
	jmp	.Lp2_tail
.Lp2_done:

	addq	%rsi, %rcx		# advance to next B row
	incq	%r11
	jmp	.Lk_loop
.Lk_done:

	addq	%rsi, %r15		# advance to next C row
	addq	%rdx, %rbx		# advance to next A row
	incq	%r10
	jmp	.Li_loop
.Li_done:

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	gemm, .-gemm

	.section	.note.GNU-stack,"",@progbits
