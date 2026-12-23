	.text
	.globl	mm3
	.type	mm3, @function

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Computes G = (A B)(C D) as  G = E * F  with  E = A * B,  F = C * D.
#
# Arguments on entry:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
#   8(%rsp) = A, 16(%rsp) = B, 24(%rsp) = F,
#   32(%rsp) = C, 40(%rsp) = D, 48(%rsp) = G
#
# After pushing 6 callee-saved registers (48 bytes) the stack arguments are:
#   A = 56(%rsp), B = 64(%rsp), F = 72(%rsp),
#   C = 80(%rsp), D = 88(%rsp), G = 96(%rsp)
#
# Register map for each product X = Y * Z (X is p x q, Y is p x r, Z is r x q):
#   rbx = i          r13 = &X[i][0]     r14 = &Y[i][0]
#   rbp = k          r15 = &Z[k][0]     r12 = Z base
#   rax = j          r10 = q & -4
#   ymm0 = broadcast of Y[i][k], ymm1/ymm2 = temporaries
# The size registers rdi/rsi/rdx/rcx/r8 and r9 are never written.

mm3:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

# ---------------------------------------------------------------
# E = A * B        p = ni (rdi), r = nk (rdx), q = nj (rsi)
# ---------------------------------------------------------------
	movq	56(%rsp), %r14		# Y = A
	movq	64(%rsp), %r12		# Z = B
	movq	%r9, %r13		# X = E
	xorl	%ebx, %ebx		# i = 0
	movq	%rsi, %r10
	andq	$-4, %r10		# r10 = q & -4
.L1_i:
	cmpq	%rdi, %rbx
	jge	.L1_end
	# zero row X[i][0..q)
	xorl	%eax, %eax
	vxorpd	%ymm1, %ymm1, %ymm1
.L1_zv:
	cmpq	%r10, %rax
	jge	.L1_zs
	vmovupd	%ymm1, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.L1_zv
.L1_zs:
	cmpq	%rsi, %rax
	jge	.L1_zd
	movq	$0, (%r13,%rax,8)
	incq	%rax
	jmp	.L1_zs
.L1_zd:
	# X[i][:] += Y[i][k] * Z[k][:] for k = 0..r-1
	movq	%r12, %r15		# r15 = Z
	xorl	%ebp, %ebp		# k = 0
.L1_k:
	cmpq	%rdx, %rbp
	jge	.L1_kd
	vbroadcastsd (%r14,%rbp,8), %ymm0
	xorl	%eax, %eax		# j = 0
.L1_jv:
	cmpq	%r10, %rax
	jge	.L1_js
	vmovupd	(%r15,%rax,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%r13,%rax,8), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.L1_jv
.L1_js:
	cmpq	%rsi, %rax
	jge	.L1_jd
	vmovsd	(%r15,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%r13,%rax,8), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%r13,%rax,8)
	incq	%rax
	jmp	.L1_js
.L1_jd:
	leaq	(%r15,%rsi,8), %r15	# next row of Z (8*q bytes)
	incq	%rbp
	jmp	.L1_k
.L1_kd:
	leaq	(%r13,%rsi,8), %r13	# X row += q
	leaq	(%r14,%rdx,8), %r14	# Y row += r
	incq	%rbx
	jmp	.L1_i
.L1_end:

# ---------------------------------------------------------------
# F = C * D        p = nj (rsi), r = nm (r8), q = nl (rcx)
# ---------------------------------------------------------------
	movq	72(%rsp), %r13		# X = F
	movq	80(%rsp), %r14		# Y = C
	movq	88(%rsp), %r12		# Z = D
	xorl	%ebx, %ebx		# i = 0
	movq	%rcx, %r10
	andq	$-4, %r10		# r10 = q & -4
.L2_i:
	cmpq	%rsi, %rbx
	jge	.L2_end
	# zero row X[i][0..q)
	xorl	%eax, %eax
	vxorpd	%ymm1, %ymm1, %ymm1
.L2_zv:
	cmpq	%r10, %rax
	jge	.L2_zs
	vmovupd	%ymm1, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.L2_zv
.L2_zs:
	cmpq	%rcx, %rax
	jge	.L2_zd
	movq	$0, (%r13,%rax,8)
	incq	%rax
	jmp	.L2_zs
.L2_zd:
	# X[i][:] += Y[i][k] * Z[k][:] for k = 0..r-1
	movq	%r12, %r15		# r15 = Z
	xorl	%ebp, %ebp		# k = 0
.L2_k:
	cmpq	%r8, %rbp
	jge	.L2_kd
	vbroadcastsd (%r14,%rbp,8), %ymm0
	xorl	%eax, %eax		# j = 0
.L2_jv:
	cmpq	%r10, %rax
	jge	.L2_js
	vmovupd	(%r15,%rax,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%r13,%rax,8), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.L2_jv
.L2_js:
	cmpq	%rcx, %rax
	jge	.L2_jd
	vmovsd	(%r15,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%r13,%rax,8), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%r13,%rax,8)
	incq	%rax
	jmp	.L2_js
.L2_jd:
	leaq	(%r15,%rcx,8), %r15	# next row of Z (8*q bytes)
	incq	%rbp
	jmp	.L2_k
.L2_kd:
	leaq	(%r13,%rcx,8), %r13	# X row += q
	leaq	(%r14,%r8,8), %r14	# Y row += r
	incq	%rbx
	jmp	.L2_i
.L2_end:

# ---------------------------------------------------------------
# G = E * F        p = ni (rdi), r = nj (rsi), q = nl (rcx)
# ---------------------------------------------------------------
	movq	96(%rsp), %r13		# X = G
	movq	%r9, %r14		# Y = E
	movq	72(%rsp), %r12		# Z = F
	xorl	%ebx, %ebx		# i = 0
	movq	%rcx, %r10
	andq	$-4, %r10		# r10 = q & -4
.L3_i:
	cmpq	%rdi, %rbx
	jge	.L3_end
	# zero row X[i][0..q)
	xorl	%eax, %eax
	vxorpd	%ymm1, %ymm1, %ymm1
.L3_zv:
	cmpq	%r10, %rax
	jge	.L3_zs
	vmovupd	%ymm1, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.L3_zv
.L3_zs:
	cmpq	%rcx, %rax
	jge	.L3_zd
	movq	$0, (%r13,%rax,8)
	incq	%rax
	jmp	.L3_zs
.L3_zd:
	# X[i][:] += Y[i][k] * Z[k][:] for k = 0..r-1
	movq	%r12, %r15		# r15 = Z
	xorl	%ebp, %ebp		# k = 0
.L3_k:
	cmpq	%rsi, %rbp
	jge	.L3_kd
	vbroadcastsd (%r14,%rbp,8), %ymm0
	xorl	%eax, %eax		# j = 0
.L3_jv:
	cmpq	%r10, %rax
	jge	.L3_js
	vmovupd	(%r15,%rax,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%r13,%rax,8), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.L3_jv
.L3_js:
	cmpq	%rcx, %rax
	jge	.L3_jd
	vmovsd	(%r15,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%r13,%rax,8), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%r13,%rax,8)
	incq	%rax
	jmp	.L3_js
.L3_jd:
	leaq	(%r15,%rcx,8), %r15	# next row of Z (8*q bytes)
	incq	%rbp
	jmp	.L3_k
.L3_kd:
	leaq	(%r13,%rcx,8), %r13	# X row += q
	leaq	(%r14,%rsi,8), %r14	# Y row += r
	incq	%rbx
	jmp	.L3_i
.L3_end:

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	mm3, .-mm3

	.section	.note.GNU-stack,"",@progbits
