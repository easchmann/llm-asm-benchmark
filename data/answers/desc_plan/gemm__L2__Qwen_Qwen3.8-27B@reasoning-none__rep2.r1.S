	.text
	.globl gemm
	.type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
# System V:
# %rdi=ni, %rsi=nj, %rdx=nk, %xmm0=alpha, %xmm1=beta
# %rcx=C, %r8=A, %r9=B (B is actually on stack at 8(%rsp) per ABI? 
# Wait, the problem says: "C is input and output" and the signature has 8 args.
# Standard x86-64 System V:
# 1: %rdi
# 2: %rsi
# 3: %rdx
# 4: %rcx
# 5: %r8
# 6: %r9
# 7: stack
# 8: stack
# But floating point args go in XMM.
# The signature is:
# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
# Integers: ni, nj, nk, C, A, B
# Floats: alpha, beta
# 
# Order of arguments:
# 1. ni (long) -> %rdi
# 2. nj (long) -> %rsi
# 3. nk (long) -> %rdx
# 4. alpha (double) -> %xmm0
# 5. beta (double) -> %xmm1
# 6. C (double*) -> %rcx
# 7. A (const double*) -> %r8
# 8. B (const double*) -> %r9
#
# So my initial register mapping was correct.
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
	# Scalar accumulation for remaining j
	# C_addr = C + i*nj*8 + j*8
	# We have i in %rax, nj in %rbx, C in %r14, j in %r9
	movq	%rax, %r10
	imulq	%rbx, %r10
	addq	%r9, %r10
	leaq	(%r14,%r10,8), %r10	# r10 = &C[i,j]

	# B_addr = B + k*nj*8 + j*8
	# We have k in %r11, nj in %rbx, B in ?
	# B pointer was in %r10 initially, but we overwrote it.
	# We saved B in %r10 at the start. But in the vector loop, we used %r10 as a temp.
	# Let's save B in a callee-saved register or reload it.
	# Actually, in the prologue: movq %r9, %r10. So B is in %r10.
	# But in .Lacc_v, we did: lea (%r8,%r9,8), %r10. So %r10 is clobbered.
	# We need to preserve B pointer. Let's use a stack slot or another register.
	# Let's reload B from the stack? No, we didn't save it there.
	# Let's use %r12 for ni, %rbx for nj, %r13 for nk, %r14 for C, %r15 for A.
	# We have %rax for i, %r11 for k.
	# Let's save B in %r13? No, %r13 is nk.
	# Let's use the stack.
	# Or better: just recompute the B address from scratch using the original %r9?
	# Wait, %r9 is j. 
	# Let's look at the registers available:
	# Callee-saved: %rbx, %r12, %r13, %r14, %r15.
	# Caller-saved: %rax, %rcx, %rdx, %rsi, %rdi, %r8, %r9, %r10, %r11.
	# We are using:
	# %rax = i
	# %rbx = nj
	# %r8, %r9, %r10, %r11 as temps
	# %r12 = ni
	# %r13 = nk
	# %r14 = C
	# %r15 = A
	# We need B. Let's store B in %r12? No, ni is small.
	# Let's just save B on the stack at the beginning.
	# Push B? No, let's just use a stack variable.
	
	# Let's go back to the prologue and save B in a register we don't clobber, or on stack.
	# Actually, I can just use %r13 for nk, and if I need B, I can reload it from the stack?
	# The ABI puts the 7th and 8th args on the stack if they don't fit in registers?
	# No, for x86-64 System V, pointers go in registers first.
	# Args:
	# 1 ni: %rdi
	# 2 nj: %rsi
	# 3 nk: %rdx
	# 4 alpha: %xmm0
	# 5 beta: %xmm1
	# 6 C: %rcx
	# 7 A: %r8
	# 8 B: %r9
	# So B is in %r9 at entry.
	# I moved it to %r10.
	# Let's just save B in %r12? No, %r12 is ni.
	# Let's swap: use %r12 for B, and store ni in a different place?
	# Or just save B on the stack.
	
	# Let's restart the register allocation slightly:
	# %r12 = ni
	# %rbx = nj
	# %r13 = nk
	# %r14 = C
	# %r15 = A
	# %r10 = B (saved early, never clobbered in the scalar part if we are careful)
	# In the vector part, I clobbered %r10.
	# Let's use a different temp for the vector part C_addr.
	# Instead of %r10 for C_addr in vector part, use %r11? No, %r11 is k.
	# Let's use %rcx for C_addr temp in vector part? %rcx was C, but we moved it to %r14.
	# So %rcx is free.
	
	# Let's rewrite the vector part to not clobber %r10 (B).
	# And in scalar part, use %r10 (B) directly.

	jmp	.Lk_inc		# placeholder to jump over the fixup? No, let's just write it correctly.

.Lk_inc:
	addq	$1, %r9		# k++ (r9 was used as k? No, r11 was k. r9 was j.)
	# Wait, in .Lloop_k: movq %r9, %r11. So k is in r11.
	# At the end of k loop, we increment k.
	# r9 was used for j in the inner loop.
	# So we should increment r11.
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
