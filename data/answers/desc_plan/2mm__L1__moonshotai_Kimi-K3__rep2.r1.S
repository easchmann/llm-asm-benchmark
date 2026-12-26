	.text
	.globl	mm2
	.type	mm2, @function

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# Entry (SysV AMD64):
#   rdi=ni  rsi=nj  rdx=nk  rcx=nl  xmm0=alpha  xmm1=beta
#   r8=tmp  r9=A                       (GP and SSE arg registers are separate)
#   8(%rsp)=B  16(%rsp)=C  24(%rsp)=D  (only these three go on the stack)
# After "push %rbp; mov %rsp,%rbp":
#   16(%rbp)=B  24(%rbp)=C  32(%rbp)=D
#
# Register allocation (rdi/rsi/rdx/rcx are never clobbered):
#   rdi = ni (outer limit)   rbx = i
#   rsi = nj   rdx = nk   rcx = nl
#   r8  = B base (pass 1) / C base (pass 2)
#   r9  = walking row pointer: A (pass 1) / tmp (pass 2)
#   r10 = walking row pointer: tmp (pass 1) / D (pass 2)
#   r11 = j byte offset        rax = k counter
#   r12 = walking scalar pointer (A[i][k] / tmp[i][k]), +8 per k
#   r13 = walking vector pointer into B / C, +row stride per k
#   r14 = B/C row bytes = nj*8 / nl*8              (tail limit)
#   r15 = vector byte limit = (nj & -4)*8 / (nl & -4)*8
#   ymm0 = accumulator, ymm1 = matrix block, ymm2 = broadcast temp
#   ymm14 = alpha x4 (xmm14 = scalar alpha)
#   ymm15 = beta  x4 (xmm15 = scalar beta)

mm2:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	# Broadcast scalars while xmm0/xmm1 are still live
	vbroadcastsd	%xmm0, %ymm14		# alpha x4
	vbroadcastsd	%xmm1, %ymm15		# beta  x4

	# Keep the tmp base (r8) for pass 2; leaf function => red zone is safe
	mov	%r8, -48(%rbp)

# --------------------------------------------------------------------
# Pass 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
# --------------------------------------------------------------------
	mov	%r8, %r10			# r10 = &tmp[0][0], walks by nj*8
	mov	16(%rbp), %r8			# r8 = B
						# r9  = &A[0][0] already, walks by nk*8
	mov	%rsi, %r14
	shl	$3, %r14			# r14 = nj*8
	mov	%r14, %r15
	and	$-32, %r15			# r15 = (nj & -4)*8
	xor	%ebx, %ebx			# i = 0

.Lp1_i:
	cmp	%rdi, %rbx
	jge	.Lp1_done
	xor	%r11d, %r11d			# j byte offset = 0

# --- vector loop over j: 4 columns at a time ---
.Lp1_vec:
	cmp	%r15, %r11
	jge	.Lp1_tail
	vxorpd	%ymm0, %ymm0, %ymm0		# sum = 0
	xor	%eax, %eax			# k = 0
	mov	%r9, %r12			# r12 = &A[i][0]
	lea	(%r8,%r11), %r13		# r13 = &B[0][j]
.Lp1_vec_k:
	cmp	%rdx, %rax			# k < nk ?
	jge	.Lp1_vec_kd
	vmovupd	(%r13), %ymm1			# B[k][j..j+3]
	vbroadcastsd (%r12), %ymm2		# A[i][k] x4
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0		# sum += A[i][k] * B[k][j..j+3]
	add	$8, %r12			# next A[i][k]
	add	%r14, %r13			# next row of B
	inc	%rax
	jmp	.Lp1_vec_k
.Lp1_vec_kd:
	vmulpd	%ymm14, %ymm0, %ymm0		# alpha * sum
	vmovupd	%ymm0, (%r10,%r11)		# tmp[i][j..j+3]
	add	$32, %r11
	jmp	.Lp1_vec

# --- scalar tail over j: remaining nj & 3 columns ---
.Lp1_tail:
	cmp	%r14, %r11
	jge	.Lp1_row
	vxorpd	%xmm0, %xmm0, %xmm0		# sum = 0
	xor	%eax, %eax
	mov	%r9, %r12
	lea	(%r8,%r11), %r13
.Lp1_tail_k:
	cmp	%rdx, %rax
	jge	.Lp1_tail_kd
	vmovsd	(%r13), %xmm1			# B[k][j]
	vmulsd	(%r12), %xmm1, %xmm1		# A[i][k] * B[k][j]
	vaddsd	%xmm1, %xmm0, %xmm0
	add	$8, %r12
	add	%r14, %r13
	inc	%rax
	jmp	.Lp1_tail_k
.Lp1_tail_kd:
	vmulsd	%xmm14, %xmm0, %xmm0		# alpha * sum
	vmovsd	%xmm0, (%r10,%r11)		# tmp[i][j]
	add	$8, %r11
	jmp	.Lp1_tail

.Lp1_row:
	lea	(%r9,%rdx,8), %r9		# A row   += nk*8
	lea	(%r10,%rsi,8), %r10		# tmp row += nj*8
	inc	%rbx
	jmp	.Lp1_i
.Lp1_done:

# --------------------------------------------------------------------
# Pass 2: D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
# --------------------------------------------------------------------
	mov	24(%rbp), %r8			# r8 = C
	mov	-48(%rbp), %r9			# r9 = &tmp[0][0], walks by nj*8
	mov	32(%rbp), %r10			# r10 = &D[0][0], walks by nl*8
	mov	%rcx, %r14
	shl	$3, %r14			# r14 = nl*8
	mov	%r14, %r15
	and	$-32, %r15			# r15 = (nl & -4)*8
	xor	%ebx, %ebx			# i = 0

.Lp2_i:
	cmp	%rdi, %rbx
	jge	.Lp2_done
	xor	%r11d, %r11d			# j byte offset = 0

# --- vector loop over j ---
.Lp2_vec:
	cmp	%r15, %r11
	jge	.Lp2_tail
	vxorpd	%ymm0, %ymm0, %ymm0		# sum = 0
	xor	%eax, %eax			# k = 0
	mov	%r9, %r12			# r12 = &tmp[i][0]
	lea	(%r8,%r11), %r13		# r13 = &C[0][j]
.Lp2_vec_k:
	cmp	%rsi, %rax			# k < nj ?
	jge	.Lp2_vec_kd
	vmovupd	(%r13), %ymm1			# C[k][j..j+3]
	vbroadcastsd (%r12), %ymm2		# tmp[i][k] x4
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0		# sum += tmp[i][k] * C[k][j..j+3]
	add	$8, %r12			# next tmp[i][k]
	add	%r14, %r13			# next row of C
	inc	%rax
	jmp	.Lp2_vec_k
.Lp2_vec_kd:
	vmovupd	(%r10,%r11), %ymm1		# D[i][j..j+3]
	vmulpd	%ymm15, %ymm1, %ymm1		# beta * D
	vaddpd	%ymm1, %ymm0, %ymm0		# beta*D + sum
	vmovupd	%ymm0, (%r10,%r11)		# store D[i][j..j+3]
	add	$32, %r11
	jmp	.Lp2_vec

# --- scalar tail over j ---
.Lp2_tail:
	cmp	%r14, %r11
	jge	.Lp2_row
	vxorpd	%xmm0, %xmm0, %xmm0		# sum = 0
	xor	%eax, %eax
	mov	%r9, %r12
	lea	(%r8,%r11), %r13
.Lp2_tail_k:
	cmp	%rsi, %rax
	jge	.Lp2_tail_kd
	vmovsd	(%r13), %xmm1			# C[k][j]
	vmulsd	(%r12), %xmm1, %xmm1		# tmp[i][k] * C[k][j]
	vaddsd	%xmm1, %xmm0, %xmm0
	add	$8, %r12
	add	%r14, %r13
	inc	%rax
	jmp	.Lp2_tail_k
.Lp2_tail_kd:
	vmovsd	(%r10,%r11), %xmm1		# D[i][j]
	vmulsd	%xmm15, %xmm1, %xmm1		# beta * D
	vaddsd	%xmm1, %xmm0, %xmm0		# beta*D + sum
	vmovsd	%xmm0, (%r10,%r11)		# store D[i][j]
	add	$8, %r11
	jmp	.Lp2_tail

.Lp2_row:
	lea	(%r9,%rsi,8), %r9		# tmp row += nj*8
	lea	(%r10,%rcx,8), %r10		# D row   += nl*8
	inc	%rbx
	jmp	.Lp2_i
.Lp2_done:

	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.size	mm2, .-mm2
	.section	.note.GNU-stack,"",@progbits
