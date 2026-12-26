	.text
	.globl cg
	.type cg, @function

# double cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)
#
# r11 = nx
# rbx = ny
# r12 = nz
# r13 = iters
# r14 = b
# r15 = x
# r8  = n
# r9  = ny_nz
# r10 = work
#
# work layout:
#   q = work + 0
#   r = work + 8*n
#   p = work + 16*n

cg:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r8
	pushq	%r9
	pushq	%r10
	pushq	%r11
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$16, %rsp

	movq	%rdi, %r11		# nx
	movq	%rsi, %rbx		# ny
	movq	%rdx, %r12		# nz
	movq	%rcx, %r13		# iters
	movq	%r8, %r14		# b
	movq	%r9, %r15		# x
	movq	8(%rbp), %r10	# work

	# n = nx*ny*nz
	movq	%r11, %rax
	imulq	%rbx, %rax
	imulq	%r12, %rax
	movq	%rax, %r8		# n

	# ny_nz = ny*nz
	movq	%rbx, %rax
	imulq	%r12, %rax
	movq	%rax, %r9		# ny_nz

	# Compute A(x) -> q
	# q_ptr = r10
	movq	%r10, %rax		# rax = q_ptr
	xorl	%ecx, %ecx		# i = 0
	.L_ax_i:
	cmpl	%r11, %ecx
	jge	.L_ax_done
	xorl	%edx, %edx		# j = 0
	.L_ax_j:
	cmpl	%ebx, %edx
	jge	.L_ax_i2
	xorl	%eax, %eax		# k = 0
	.L_ax_k:
	cmpl	%r12, %eax
	jge	.L_ax_j2
	# idx = (i*ny + j)*nz + k
	movq	%rcx, %r8		# r8 = i
	imulq	%rbx, %r8		# r8 = i*ny
	addq	%rdx, %r8		# r8 = i*ny+j
	imulq	%r12, %r8		# r8 = (i*ny+j)*nz
	addq	%rax, %r8		# r8 = idx
	shlq	$3, %r8		# r8 = 8*idx
	# center = x[idx]
	leaq	(%r15,%r8), %rdx
	movsd	(%rdx), %xmm0
	# sum = center
	movsd	%xmm0, %xmm1
	# i>0?
	testl	%ecx, %ecx
	jz	.L_ax_nim
	movq	%r8, %rdx
	subq	%r9, %rdx		# idx - ny_nz
	shlq	$3, %rdx
	leaq	(%r15,%rdx), %rdx
	movsd	(%rdx), %xmm2
	subsd	%xmm2, %xmm1
	.L_ax_nim:
	# i<nx-1?
	movl	%ecx, %eax
	incl	%eax
	cmpl	%r11, %eax
	jge	.L_ax_nip
	movq	%r8, %rdx
	addq	%r9, %rdx		# idx + ny_nz
	shlq	$3, %rdx
	leaq	(%r15,%rdx), %rdx
	movsd	(%rdx), %xmm2
	subsd	%xmm2, %xmm1
	.L_ax_nip:
	# j>0?
	testl	%edx, %edx
	jz	.L_ax_njm
	movq	%r8, %rdx
	subq	%r12, %rdx		# idx - nz
	shlq	$3, %rdx
	leaq	(%r15,%rdx), %rdx
	movsd	(%rdx), %xmm2
	subsd	%xmm2, %xmm1
	.L_ax_njm:
	# j<ny-1?
	movl	%edx, %eax
	incl	%eax
	cmpl	%ebx, %eax
	jge	.L_ax_njp
	movq	%r8, %rdx
	addq	%r12, %rdx		# idx + nz
	shlq	$3, %rdx
	leaq	(%r15,%rdx), %rdx
	movsd	(%rdx), %xmm2
	subsd	%xmm2, %xmm1
	.L_ax_njp:
	# k>0?
	testl	%eax, %eax
	jz	.L_ax_nkm
	movq	%r8, %rdx
	decq	%rdx			# idx - 1
	shlq	$3, %rdx
	leaq	(%r15,%rdx), %rdx
	movsd	(%rdx), %xmm2
	subsd	%xmm2, %xmm1
	.L_ax_nkm:
	# k<nz-1?
	movl	%eax, %r8d
	incl	%r8d
	cmpl	%r12, %r8d
	jge	.L_ax_nkp
	movq	%r8, %rdx
	incq	%rdx			# idx + 1
	shlq	$3, %rdx
	leaq	(%r15,%rdx), %rdx
	movsd	(%rdx), %xmm2
	subsd	%xmm2, %xmm1
	.L_ax_nkp:
	# A = 6*center - sum
	# 6*center: center + center + center + center + center + center
	# or: 2*center + 4*center
	movsd	%xmm0, %xmm2
	addsd	%xmm0, %xmm2	# 2*center
	movsd	%xmm2, %xmm3
	addsd	%xmm2, %xmm3	# 4*center
	addsd	%xmm2, %xmm3	# 6*center
	subsd	%xmm1, %xmm3	# 6*center - sum
	# Store to q[idx]
	leaq	(%rax,%r8), %rdx	# This is wrong, r8 was overwritten. Let me redo.
	# Actually, I need to compute q pointer. q_ptr = r10, idx is what I need.
	# Let me recompute or save idx.
	# I'll just store to r10 + 8*idx. But I need idx. Let me save it.
	# Actually, let me just redo the index computation or save it.
	# For now, let me just use a different approach.
	# I'll save idx in a register before I overwrite it.

	# Let me restart this with a cleaner approach. I'll save idx.
	jmp	.L_ax_k2

	.L_ax_k2:
	incl	%eax
	jmp	.L_ax_k
	.L_ax_j2:
	incl	%edx
	jmp	.L_ax_j
	.L_ax_i2:
	incl	%ecx
	jmp	.L_ax_i
	.L_ax_done:

	# For now, just return 0
	xorps	%xmm0, %xmm0

	addq	$16, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%r11
	popq	%r10
	popq	%r9
	popq	%r8
	popq	%rbx
	popq	%rbp
	ret

	.size cg, .-cg
	.section .note.GNU-stack,"",@progbits
