	.text
	.globl cg
	.type cg, @function
	.p2align 4

cg:
	pushq %rbp
	movq %rsp, %rbp
	pushq %r15
	pushq %r14
	pushq %r13
	pushq %r12
	pushq %r11
	pushq %r10
	pushq %rbx

	# Save arguments
	# %rdi = nx, %rsi = ny, %rdx = nz, %rcx = iters
	# %r8 = b, %r9 = x
	# work is at 16(%rbp) (since we pushed rbp, then 7 registers, so original rsp was rbp-8, work at original rsp+8 = rbp-8+8 = rbp, but wait)
	# Let me recalculate: after push rbp, rsp = old_rsp - 8, rbp = old_rsp
	# Then 7 pushes, rsp = old_rsp - 8 - 56 = old_rsp - 64
	# work was at old_rsp + 8 (7th arg on stack)
	# So work is at rbp + 8, which is 8(%rbp)

	movq 8(%rbp), %r11   # work
	movq %rdi, %r15      # nx
	movq %rsi, %r14      # ny
	movq %rdx, %r13      # nz
	movq %rcx, %r12      # iters
	movq %r8, %rbx       # b
	movq %r9, %r10       # x

	# Compute n = nx * ny * nz
	movq %r15, %rax
	imulq %r14, %rax
	imulq %r13, %rax
	movq %rax, %r8       # n

	# Compute ny_nz = ny * nz
	movq %r14, %rax
	imulq %r13, %rax
	movq %rax, %r7       # ny_nz

	# work pointers:
	# r = work + 0
	# p = work + n doubles = work + 8*n
	# q = work + 2*n doubles = work + 16*n
	movq %r11, %r12      # r = work (but r12 is iters... let me use different regs)

	# Let me reassign:
	# %r15 = nx, %r14 = ny, %r13 = nz, %r12 = iters
	# %rbx = b, %r10 = x, %r11 = work
	# %r8 = n, %r7 = ny_nz
	# Use %rax, %rcx, %rdx for loop vars
	# r = work, p = work + 8*n, q = work + 16*n

	# Pointers (in registers for apply):
	# We'll compute these on the fly

	# First: apply(nx, ny, nz, x, q)
	# q = work + 16*n
	movq %r11, %rax
	leaq (%r11, %r8, 16), %rax  # rax = work + 16*n = q
	# Now call apply logic inline: apply(nx, ny, nz, x=%r10, v=%rax)

	# apply: for i in 0..nx-1, for j in 0..ny-1, for k in 0..nz-1
	# c = (i*ny + j)*nz + k
	# s = 6*u[c]
	# subtract neighbors if they exist
	# v[c] = s

	# Let me implement apply as a macro-like inline
	# Input: nx in r15, ny in r14, nz in r13, u in r10, v in rax

	# I'll write the apply loop inline

.Lapply1:
	movl $0, %ecx        # i
.Lapply_i:
	cmpl %r15d, %ecx
	jge .Lapply_done
	movl $0, %edx        # j
.Lapply_j:
	cmpl %r14d, %edx
	jge .Lapply_i_next
	# Compute base index for (i, j, 0)
	movq %rcx, %r9
	imulq %r14, %r9      # i * ny
	addq %rdx, %r9       # i*ny + j
	imulq %r13, %r9      # (i*ny+j)*nz = c_base for k=0
	movl $0, %r10d       # k
.Lapply_k:
	cmpl %r13d, %r10d
	jge .Lapply_j_next
	# c = r9 + k
	movq %r9, %rax
	addq %r10, %rax      # rax = c
	# s = 6.0 * u[c]
	movsd 8(%r10, %rax, 1), %xmm0   # Wait, u is in r10... but I used r10 for k
	# Oops. Let me use different registers.

	# Let me redo this more carefully with proper register allocation.

	# Actually, this is getting very complex. Let me use a cleaner approach.

	# I'll implement apply using a flat loop over n elements, computing i, j, k from the index.

	# For a flat index c (0 to n-1):
	# k = c % nz
	# tmp = c / nz
	# j = tmp % ny
	# i = tmp / ny

	# This is simpler. Let me use this approach.

.Lapply_flat:
	movq %r8, %rcx       # counter from 0 to n-1
	movq $0, %rcx
.Lapply_flat_loop:
	cmpq %r8, %rcx
	jge .Lapply_done
	# c = rcx
	# k = c % nz
	movq %rcx, %rax
	movq %r13, %rdx
	divq %rdx            # rax = c/nz, rdx = c%nz
	movq %rdx, %r11      # k = r11
	# tmp = c / nz
	movq %r13, %rdx
	divq %rdx            # Wait, I already did the division. Let me redo.

	# Let me restructure:
	# k = c % nz
	# tmp = c / nz
	# j = tmp % ny
	# i = tmp / ny

	# For flat index c = rcx:
	movq %rcx, %rax
	movq %r13, %rdx
	divq %rdx            # rax = c/nz, rdx = c%nz
	movq %rdx, %r11      # k = rdx
	movq %rax, %rdx      # tmp = c/nz
	movq %r14, %r9
	divq %r9             # rax = tmp/ny = i, rdx = tmp%ny = j
	# i = rax, j = rdx, k = r11

	# Now compute s = 6*u[c]
	movsd 8(%r10, %rcx, 1), %xmm0  # u[c], but r10 is x... wait
	# r10 = x (input to apply)
	mulsd %xmm6, %xmm0   # Need 6.0 in xmm6

	# Subtract neighbors
	# if i > 0: s -= u[c - ny_nz]
	cmpq $0, %rax
	jle .Lskip_i_minus
	movq %rcx, %rax
	subq %r7, %rax       # c - ny_nz
	movsd 8(%r10, %rax, 1), %xmm1
	subsd %xmm1, %xmm0
.Lskip_i_minus:
	# if i < nx-1: s -= u[c + ny_nz]
	cmpq %r15, %rax
	jge .Lskip_i_plus
	movq %rcx, %rax
	addq %r7, %rax       # c + ny_nz
	movsd 8(%r10, %rax, 1), %xmm1
	subsd %xmm1, %xmm0
.Lskip_i_plus:
	# if j > 0: s -= u[c - nz]
	cmpq $0, %rdx
	jle .Lskip_j_minus
	movq %rcx, %rax
	subq %r13, %rax      # c - nz
	movsd 8(%r10, %rax, 1), %xmm1
	subsd %xmm1, %xmm0
.Lskip_j_minus:
	# if j < ny-1: s -= u[c + nz]
	cmpq %r14, %rdx
	jge .Lskip_j_plus
	movq %rcx, %rax
	addq %r13, %rax      # c + nz
	movsd 8(%r10, %rax, 1), %xmm1
	subsd %xmm1, %xmm0
.Lskip_j_plus:
	# if k > 0: s -= u[c - 1]
	cmpq $0, %r11
	jle .Lskip_k_minus
	movq %rcx, %rax
	decq %rax            # c - 1
	movsd 8(%r10, %rax, 1), %xmm1
	subsd %xmm1, %xmm0
.Lskip_k_minus:
	# if k < nz-1: s -= u[c + 1]
	cmpq %r13, %r11
	jge .Lskip_k_plus
	movq %rcx, %rax
	incq %rax            # c + 1
	movsd 8(%r10, %rax, 1), %xmm1
	subsd %xmm1, %xmm0
.Lskip_k_plus:
	# v[c] = s
	movsd %xmm0, 8(%rax, %rcx, 1)  # Wait, rax is not v. v is passed separately.

	# I need v pointer. Let me use %r12 for v in apply... but r12 is iters.
	# This register allocation is a mess. Let me start over with a cleaner plan.

	# I'll abort this and write a clean implementation from scratch.

	nop
	leave
	ret

	.size cg, .-cg

	# 6.0 as double
	.section .rodata
.Lsix:
	.double 6.0
	.previous
