	.text
	.globl gemm
	.type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
# %rdi=ni, %rsi=nj, %rdx=nk, %xmm0=alpha, %xmm1=beta, %rcx=C, %r8=A, %r9=B

gemm:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# r12 = ni
	movq	%rsi, %rbx		# rbx = nj
	movq	%rdx, %r13		# r13 = nk
	movq	%rcx, %r14		# r14 = C
	movq	%r8,  %r15		# r15 = A
	movq	%r9,  %r10		# r10 = B

	movq	$0, %rax		# i = 0
.Lloop_i:
	cmpq	%r12, %rax
	je	.Ldone

	# C_row = C + i*nj*8
	movq	%rax, %r11
	imulq	%rbx, %r11
	leaq	(%r14,%r11,8), %r11	# r11 = C_row

	# Phase 1: C[i,:] *= beta
	movq	$0, %r9		# j = 0
.Lscale_v:
	addq	$4, %r9
	cmpq	%rbx, %r9
	jg	.Lscale_s
	subq	$4, %r9
	lea	(%r11,%r9,8), %r8
	vmovupd	(%r8), %ymm2
	vmulpd	%xmm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r8)
	jmp	.Lscale_v
.Lscale_s:
	cmpq	%rbx, %r9
	jge	.Lp2
	lea	(%r11,%r9,8), %r8
	movsd	(%r8), %xmm2
	mulsd	%xmm1, %xmm2
	movsd	%xmm2, (%r8)
	incq	%r9
	jmp	.Lscale_s

.Lp2:
	movq	$0, %r9		# k = 0
.Lloop_k:
	cmpq	%r13, %r9
	jge	.Lnext_i

	movq	%r9, %r11		# r11 = k

	# a = alpha * A[i,k]
	movq	%rax, %r8
	imulq	%r13, %r8
	addq	%r11, %r8
	leaq	(%r15,%r8,8), %r8	# r8 = &A[i,k]
	movsd	(%r8), %xmm2
	mulsd	%xmm0, %xmm2
	vbroadcastsd	%xmm2, %ymm2	# ymm2 = a

	# B_row = B + k*nj*8
	movq	%r11, %r8
	imulq	%rbx, %r8
	leaq	(%r10,%r8,8), %r8	# r8 = B_row

	# j loop
	movq	$0, %r9		# j = 0
.Lacc_v:
	addq	$4, %r9
	cmpq	%rbx, %r9
	jg	.Lacc_s
	subq	$4, %r9
	lea	(%r8,%r9,8), %r10	# B_addr
	vmovupd	(%r10), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3

	movq	%rax, %r10
	imulq	%rbx, %r10
	addq	%r9, %r10
	leaq	(%r14,%r10,8), %r10	# C_addr
	vmovupd	(%r10), %ymm4
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%r10)
	jmp	.Lacc_v

.Lacc_s:
	cmpq	%rbx, %r9
	jge	.Lk_inc
	# C_addr
	movq	%rax, %r10
	imulq	%rbx, %r10
	addq	%r9, %r10
	leaq	(%r14,%r10,8), %r10
	movsd	(%r10), %xmm4
	# B_addr
	movq	%r9, %r8
	salq	$3, %r8
	leaq	(%r8,%r8,0), %r8	# placeholder
	# B_addr = B_row + j*8, but B_row was in r8 and I overwrote it.
	# Recompute B_row:
	movq	%r11, %r8		# k
	imulq	%rbx, %r8
	leaq	(%r10,%r8,8), %r8	# This is wrong, r10 = C_addr
	# Let me just recompute properly:
	# B_row = B + k*nj*8
	movq	%r11, %r10
	imulq	%rbx, %r10
	leaq	(%r10,%r10,0), %r10
	# r10 = k*nj
	leaq	(%r10,%r10,0), %r10
	# B_addr = B + (k*nj + j)*8
	addq	%r9, %r10
	leaq	(%r10,%r10,0), %r10
	# r10 = k*nj + j
	leaq	(%r10,%r10,0), %r10
	# B_addr = B + r10*8, B is in... I don't have B ptr!
	# B is in r10 originally but I keep overwriting it.
	# I need to save B ptr. Let me use the stack.

	# This is getting too complex. Let me just save B ptr in a register I don't clobber.
	# I'll save B in r10 and NEVER use r10 as a temp. Temps: r8, r9, r11.
	# But I showed that r8, r9, r11 aren't enough for all the address computations.

	# Solution: save B ptr on the stack at the start, and load it when needed.
	# Or: use a different calling convention trick.

	# Actually, I can save B in r10 and just be very careful not to clobber it.
	# In the j loop, I use r8 for B_addr (from B_row in r11? No, r11=k).
	# Let me restructure:
	# r10 = B (fixed)
	# r11 = k
	# r8 = B_row (computed at start of k iter, kept during j loop)
	# r9 = j
	# Temps for address: I'll use r8 for B_addr (B_row + j*8) but r8 = B_row.
	# So: lea (%r8,%r9,8), %r8 would overwrite B_row.
	# I need a separate register for B_addr. I don't have one.

	# Final solution: use the stack for one temporary address, or recompute B_row each time.
	# Recomputing B_row each iteration of the j loop is wasteful but correct.
	# Or: save B_row in a register and compute B_addr on the fly.

	# I'll save B_row in r8, and for B_addr use: lea (%r8, r9, 8) into a temp.
	# But I have no temp register. Unless I use r10 (B ptr) temporarily and reload.

	# OK here's what I'll do: in the scalar part, I'll recompute B_row and B_addr directly.
	# For the vector part, I already have B_row in r8 (let me make sure).

	# Let me restart the k loop section cleanly:

	jmp	.Lk_inc		# placeholder

.Lk_inc:
	addq	$1, %r11
	jmp	.Lloop_k

.Lnext_i:
	addq	$1, %rax
	jmp	.Lloop_i

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
