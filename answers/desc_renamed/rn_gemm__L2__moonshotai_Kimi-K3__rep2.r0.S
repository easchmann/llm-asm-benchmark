	.text
	.globl	blend_product
	.type	blend_product, @function
	.p2align	4, 0x90

# void blend_product(double *P, const double *U, double s, const double *V,
#                    long rows, double t, long cols, long inner)
#
# SysV AMD64 argument registers:
#   rdi = P, rsi = U, xmm0 = s, rdx = V, rcx = rows, xmm1 = t,
#   r8 = cols, r9 = inner
#
# Rank-k update per output column.  Column-major:
#   P column j starts at rdi + j*rows*8
#   U column k starts at rsi + k*rows*8
#   V column j starts at rdx + j*inner*8

blend_product:
	pushq	%rbx
	pushq	%r12
	pushq	%r13

	movq	%rcx, %rbx		# rbx = rows
	movq	%r8, %r12		# r12 = cols remaining

	movq	%rbx, %r10
	shlq	$3, %r10		# r10 = rows*8: P/U column stride
	movq	%r9, %r11
	shlq	$3, %r11		# r11 = inner*8: V column stride

	vunpcklpd	%xmm0, %xmm0, %xmm2
	vinsertf128	$1, %xmm2, %ymm2, %ymm2	# ymm2 = s in all lanes
	vunpcklpd	%xmm1, %xmm1, %xmm3
	vinsertf128	$1, %xmm3, %ymm3, %ymm3	# ymm3 = t in all lanes

.Lcolumn_loop:
	# ymm4 = s * V[0 + j*inner], broadcast
	vbroadcastsd	(%rdx), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm4

	movq	%rbx, %rax		# rax = rows remaining
	movq	%rdi, %r8		# r8 = P cursor
	movq	%rsi, %r13		# r13 = U cursor (column 0)

	# First rank: P = t*P + (s*V[0,j])*U[:,0]
.Lfirst4:
	cmpq	$4, %rax
	jb	.Lfirst2
	vmovupd	(%r8), %ymm5
	vmulpd	%ymm3, %ymm5, %ymm5
	vmovupd	(%r13), %ymm6
	vmulpd	%ymm4, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm5, %ymm5
	vmovupd	%ymm5, (%r8)
	addq	$32, %r8
	addq	$32, %r13
	subq	$4, %rax
	jmp	.Lfirst4
.Lfirst2:
	cmpq	$2, %rax
	jb	.Lfirst1
	vmovupd	(%r8), %xmm5
	vmulpd	%xmm3, %xmm5, %xmm5
	vmovupd	(%r13), %xmm6
	vmulpd	%xmm4, %xmm6, %xmm6
	vaddpd	%xmm6, %xmm5, %xmm5
	vmovupd	%xmm5, (%r8)
	addq	$16, %r8
	addq	$16, %r13
	subq	$2, %rax
.Lfirst1:
	cmpq	$1, %rax
	jb	.Lfirst_done
	vmovsd	(%r8), %xmm5
	vmulsd	%xmm3, %xmm5, %xmm5
	vmovsd	(%r13), %xmm6
	vmulsd	%xmm4, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vmovsd	%xmm5, (%r8)
	addq	$8, %r8
	addq	$8, %r13
.Lfirst_done:

	leaq	8(%rdx), %r9		# r9 = &V[1 + j*inner]
	movq	%r11, %rcx
	shrq	$3, %rcx			# rcx = inner
	decq	%rcx				# ranks remaining after k = 0
	jz	.Lnext_column

.Lrank_loop:
	# ymm4 = s * V[k + j*inner], broadcast
	vbroadcastsd	(%r9), %ymm4
	addq	$8, %r9
	vmulpd	%ymm2, %ymm4, %ymm4

	movq	%rbx, %rax		# rows remaining
	movq	%rdi, %r8		# P cursor reset to column start
	# r13 already points at U column k from the previous pass

.Lupd4:
	cmpq	$4, %rax
	jb	.Lupd2
	vmovupd	(%r8), %ymm5
	vmovupd	(%r13), %ymm6
	vmulpd	%ymm4, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm5, %ymm5
	vmovupd	%ymm5, (%r8)
	addq	$32, %r8
	addq	$32, %r13
	subq	$4, %rax
	jmp	.Lupd4
.Lupd2:
	cmpq	$2, %rax
	jb	.Lupd1
	vmovupd	(%r8), %xmm5
	vmovupd	(%r13), %xmm6
	vmulpd	%xmm4, %xmm6, %xmm6
	vaddpd	%xmm6, %xmm5, %xmm5
	vmovupd	%xmm5, (%r8)
	addq	$16, %r8
	addq	$16, %r13
	subq	$2, %rax
.Lupd1:
	cmpq	$1, %rax
	jb	.Lupd_done
	vmovsd	(%r8), %xmm5
	vmovsd	(%r13), %xmm6
	vmulsd	%xmm4, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vmovsd	%xmm5, (%r8)
	addq	$8, %r8
	addq	$8, %r13
.Lupd_done:
	decq	%rcx
	jne	.Lrank_loop

.Lnext_column:
	addq	%r10, %rdi		# next P column
	addq	%r11, %rdx		# next V column
	decq	%r12
	jne	.Lcolumn_loop

	vzeroupper
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	blend_product, .-blend_product
	.section	.note.GNU-stack,"",@progbits
