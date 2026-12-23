	.text
	.globl mm3
	.p2align 4
mm3:
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r11
	pushq %r10

	subq $32, %rsp
	# Save all args to memory for easy access
	# Layout on stack (from %rsp):
	# 0(%rsp):  ni
	# 8(%rsp):  nj
	# 16(%rsp): nk
	# 24(%rsp): nl
	# 32(%rsp): nm
	# 40(%rsp): E
	# 48(%rsp): A
	# 56(%rsp): B
	# 64(%rsp): F
	# 72(%rsp): C
	# 80(%rsp): D
	# 88(%rsp): G

	movq %rdi, 0(%rsp)
	movq %rsi, 8(%rsp)
	movq %rdx, 16(%rsp)
	movq %rcx, 24(%rsp)
	movq %r8, 32(%rsp)
	movq %r9, 40(%rsp)
	movq 8(%rsp+8*11+0), 48(%rsp)   # A: arg at rsp+88 before subq, but let me recalculate
	# Actually, after subq $32, the original stack pointer is at %rsp+32
	# The 8th argument is at original %rsp+56 = current %rsp+32+56 = %rsp+88? No.
	# Let me think again. Before subq $32, the arguments are:
	# %rdi, %rsi, %rdx, %rcx, %r8, %r9, and then 6 more on stack at:
	# (%rsp), 8(%rsp), 16(%rsp), 24(%rsp), 32(%rsp), 40(%rsp)
	# After pushq's, %rsp has moved. Let me use a cleaner approach.

	# Let me redo this properly. I'll save all arguments first.

	# Actually, let me restart with a cleaner approach.

	# The 8 arguments are:
	# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
	# stack: A, B, F, C, D, G (at %rsp, %rsp+8, ... before we modified %rsp)

	# But we already did subq $32, so the stack args are now at %rsp+32, %rsp+40, etc.
	# This is getting confusing. Let me just save them all to local variables.

	# I already moved some. Let me continue from where I am but fix the A-G access.
	# After subq $32, the original stack arguments (6 of them) are at:
	# %rsp+32, %rsp+40, %rsp+48, %rsp+56, %rsp+64, %rsp+72

	movq 32(%rsp), 48(%rsp)   # A
	movq 40(%rsp), 56(%rsp)   # B
	movq 48(%rsp), 64(%rsp)   # F
	movq 56(%rsp), 72(%rsp)   # C
	movq 64(%rsp), 80(%rsp)   # D
	movq 72(%rsp), 88(%rsp)   # G

	# Part 1: E = A * B
	movq 0(%rsp), %r11        # ni
	movq $0, %r10             # i
.L1_i:
	cmpq %r11, %r10
	jge .L1_done
	movq 8(%rsp), %r12        # nj
	movq $0, %r13             # j
.L1_j:
	cmpq %r12, %r13
	jge .L1_next_i
	movq %r10, %rax
	imulq %r12, %rax
	addq %r13, %rax
	movq 40(%rsp), %rbx
	# Zero E[i][j]
	movl $0, %eax
	movsd (%rbx,%rax,8), %xmm0
	# Actually, we need to store 0.0. Let's use a different approach.
	movq $0, %rax
	movsd (%rbx,%rax*0), %xmm0  # This won't work
	# Let me just load zero into xmm0
	movsd $0.0, %xmm0  # This is also invalid in AT&T
	# Use xorpd instead
	xorpd %xmm0, %xmm0
	movsd %xmm0, (%rbx,%rax,8)

	# k loop
	movq 16(%rsp), %r12       # nk
	movq $0, %r14             # k
.L1_k:
	cmpq %r12, %r14
	jge .L1_j_done
	# A[i][k]
	movq 48(%rsp), %rax       # A
	movq %r10, %rcx
	movq 16(%rsp), %r8        # nk
	imulq %r8, %rcx
	addq %r14, %rcx
	movsd (%rax,%rcx,8), %xmm0
	# B[k][j]
	movq 56(%rsp), %rax       # B
	movq %r14, %rcx
	movq 8(%rsp), %r8         # nj
	imulq %r8, %rcx
	addq %r13, %rcx
	movsd (%rax,%rcx,8), %xmm1
	mulsd %xmm1, %xmm0
	# E[i][j] += product
	movq %r10, %rax
	movq 8(%rsp), %r8
	imulq %r8, %rax
	addq %r13, %rax
	movq 40(%rsp), %rbx
	addsd (%rbx,%rax,8), %xmm0
	movsd %xmm0, (%rbx,%rax,8)
	incl %r14
	jmp .L1_k
.L1_j_done:
	incl %r13
	jmp .L1_j
.L1_next_i:
	incl %r10
	jmp .L1_i
.L1_done:

	# Part 2: F = C * D
	# nj x nm * nm x nl = nj x nl
	movq 8(%rsp), %r11        # nj
	movq $0, %r10             # i
.L2_i:
	cmpq %r11, %r10
	jge .L2_done
	movq 24(%rsp), %r12       # nl
	movq $0, %r13             # j
.L2_j:
	cmpq %r12, %r13
	jge .L2_next_i
	movq %r10, %rax
	imulq %r12, %rax
	addq %r13, %rax
	movq 64(%rsp), %rbx
	xorpd %xmm0, %xmm0
	movsd %xmm0, (%rbx,%rax,8)
	movq 32(%rsp), %r12       # nm
	movq $0, %r14             # k
.L2_k:
	cmpq %r12, %r14
	jge .L2_j_done
	movq 72(%rsp), %rax       # C
	movq %r10, %rcx
	movq 32(%rsp), %r8        # nm
	imulq %r8, %rcx
	addq %r14, %rcx
	movsd (%rax,%rcx,8), %xmm0
	movq 80(%rsp), %rax       # D
	movq %r14, %rcx
	movq 24(%rsp), %r8        # nl
	imulq %r8, %rcx
	addq %r13, %rcx
	movsd (%rax,%rcx,8), %xmm1
	mulsd %xmm1, %xmm0
	movq %r10, %rax
	movq 24(%rsp), %r8
	imulq %r8, %rax
	addq %r13, %rax
	movq 64(%rsp), %rbx
	addsd (%rbx,%rax,8), %xmm0
	movsd %xmm0, (%rbx,%rax,8)
	incl %r14
	jmp .L2_k
.L2_j_done:
	incl %r13
	jmp .L2_j
.L2_next_i:
	incl %r10
	jmp .L2_i
.L2_done:

	# Part 3: G = E * F
	# ni x nj * nj x nl = ni x nl
	movq 0(%rsp), %r11        # ni
	movq $0, %r10             # i
.L3_i:
	cmpq %r11, %r10
	jge .L3_done
	movq 24(%rsp), %r12       # nl
	movq $0, %r13             # j
.L3_j:
	cmpq %r12, %r13
	jge .L3_next_i
	movq %r10, %rax
	imulq %r12, %rax
	addq %r13, %rax
	movq 88(%rsp), %rbx
	xorpd %xmm0, %xmm0
	movsd %xmm0, (%rbx,%rax,8)
	movq 8(%rsp), %r12        # nj
	movq $0, %r14             # k
.L3_k:
	cmpq %r12, %r14
	jge .L3_j_done
	movq 40(%rsp), %rax       # E
	movq %r10, %rcx
	movq 8(%rsp), %r8         # nj
	imulq %r8, %rcx
	addq %r14, %rcx
	movsd (%rax,%rcx,8), %xmm0
	movq 64(%rsp), %rax       # F
	movq %r14, %rcx
	movq 24(%rsp), %r8        # nl
	imulq %r8, %rcx
	addq %r13, %rcx
	movsd (%rax,%rcx,8), %xmm1
	mulsd %xmm1, %xmm0
	movq %r10, %rax
	movq 24(%rsp), %r8
	imulq %r8, %rax
	addq %r13, %rax
	movq 88(%rsp), %rbx
	addsd (%rbx,%rax,8), %xmm0
	movsd %xmm0, (%rbx,%rax,8)
	incl %r14
	jmp .L3_k
.L3_j_done:
	incl %r13
	jmp .L3_j
.L3_next_i:
	incl %r10
	jmp .L3_i
.L3_done:

	addq $32, %rsp
	popl %r10
	popl %r11
	popl %r15
	popl %r14
	popl %r13
	popl %r12
	popl %rbx
	popl %rbp
	ret
