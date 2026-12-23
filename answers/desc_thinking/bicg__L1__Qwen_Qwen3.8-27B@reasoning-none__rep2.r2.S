	.text
	.globl	bicg
	.type	bicg, @function

bicg:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbx    # m
	movq	%rsi, %r12    # n
	movq	%rdx, %r13    # A
	movq	%rcx, %r14    # s
	movq	%r8,  %r15    # q
	movq	%r9,  %r10    # p (use r10 for p base)
	# r11 = r base

	# Save r base pointer
	movq	%rdi, %r11    # wait, rdi was m. Let me re-check calling convention.
	# System V: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, r10=r
	
	# So: r10 should be p, and we need r base. Let's fix:
	# Actually in System V AMD64:
	# arg1: rdi = m
	# arg2: rsi = n
	# arg3: rdx = A
	# arg4: rcx = s
	# arg5: r8 = q
	# arg6: r9 = p
	# arg7: r10 = r
	# arg8: r11 = not used (caller-saved, but 8th arg)
	
	# So r10 = r (the 7th argument), r9 = p (6th argument)
	# Let me redo the register assignments properly:
	
	# Actually I made an error. Let me be very careful:
	# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
	# arg1 m: rdi
	# arg2 n: rsi
	# arg3 A: rdx
	# arg4 s: rcx
	# arg5 q: r8
	# arg6 p: r9
	# arg7 r: r10
	
	# So:
	# rbx = m
	# r12 = n
	# r13 = A
	# r14 = s
	# r15 = q
	# r9  = p (caller-saved, but we can use it since we saved nothing yet)
	# r10 = r (caller-saved, but we can use it)
	
	# Let me reload to be safe:
	movq	%r9, %r11    # r11 = p base
	movq	%r10, %r12   # wait, r12 is n. Let me use different regs.
	
	# I need to be more careful. Let me restart with clean register plan:
	# After saving callee-saved regs, I have: r12, r13, r14, r15, rbx available
	# Plus caller-saved: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11
	
	# Plan:
	# rbx = m
	# r12 = n  
	# r13 = A
	# r14 = s
	# r15 = q
	# r8 = p
	# r9 = r
	# r10, r11, rax, rcx, rdx, rsi, rdi for temps
	
	movq	%rdi, %rbx
	movq	%rsi, %r12
	movq	%rdx, %r13
	movq	%rcx, %r14
	movq	%r8,  %r15
	movq	%r9,  %r10    # r10 = p
	movq	%r11, %r11    # r11 = r (arg7 is r11? No!)
	
	# Wait, 7th argument is in r10, not r11. Let me double-check.
	# AMD64 System V ABI:
	# 1st: rdi, 2nd: rsi, 3rd: rdx, 4th: rcx, 5th: r8, 6th: r9, 7th: r10, 8th: r11
	# So arg7 (r) is in r10, arg6 (p) is in r9.
	
	movq	%r9,  %r11    # r11 = p (6th arg)
	movq	%r10, %r8     # r8 = r (7th arg)
	# Now:
	# rbx = m, r12 = n, r13 = A, r14 = s, r15 = q
	# r11 = p, r8 = r
	# r9, r10, rax, rcx, rdx, rsi, rdi free
	
	# Zero s: s[0..m-1] = 0
	movq	%r14, %rdi
	movq	%rbx, %rcx
	vxorpd	%xmm0, %xmm0, %xmm0
	movsd	%xmm0, (%rdi)
	decq	%rcx
	jle	.Lzeroed
.Lzero_loop:
	addq	$8, %rdi
	movsd	%xmm0, (%rdi)
	decq	%rcx
	jg	.Lzero_loop
.Lzeroed:

	# Main loop: for i in 0..n-1
	movq	$0, %rax
	cmpq	%r12, %rax
	je	.Ldone

.Lrow_loop:
	# row_ptr = A + i*m*8
	movq	%rax, %rcx
	imulq	%rbx, %rcx
	leaq	(%r13, %rcx, 8), %rdx	# rdx = &A[i][0]

	# r_i = r[i]
	movsd	(%r8, %rax, 8), %xmm1

	# q_i = 0
	vxorpd	%xmm2, %xmm2, %xmm2

	# Inner loop over j=0..m-1
	movq	%rbx, %rcx		# rcx = m (j counter)
	movq	%r14, %rsi		# rsi = &s[0]
	movq	%r11, %rdi		# rdi = &p[0]
	movq	%rdx, %rcx		# wait, rcx is already set to m. Let me use r9 for row ptr.
	
	# Let me use:
	# r9 = current row pointer (A[i][j])
	# rsi = &s[j]
	# rdi = &p[j]
	movq	%r13, %r9		# no, r9 is... let me use r10
	movq	%rax, %r10
	imulq	%rbx, %r10
	leaq	(%r13, %r10, 8), %r9	# r9 = &A[i][0]
	
	movq	%rbx, %rcx		# rcx = j counter
	movq	%r14, %rsi		# rsi = &s[0]
	movq	%r11, %rdi		# rdi = &p[0]

.Linner:
	# j loop
	movsd	(%r9), %xmm3		# xmm3 = A[i][j]
	movsd	(%rdi), %xmm4		# xmm4 = p[j]
	mulsd	%xmm3, %xmm4		# xmm4 = A*p
	addsd	%xmm4, %xmm2		# xmm2 += A*p  (q_i)
	# s[j] += r_i * A[i][j]
	mulsd	%xmm1, %xmm3		# xmm3 = r_i * A[i][j]
	addsd	%xmm3, (%rsi)		# s[j] += r_i * A

	addq	$8, %r9
	addq	$8, %rsi
	addq	$8, %rdi
	decq	%rcx
	jg	.Linner

	# Store q[i]
	movsd	%xmm2, (%r15, %rax, 8)

	incq	%rax
	cmpq	%r12, %rax
	jl	.Lrow_loop
.Ldone:

	popl	%r15
	popl	%r14
	popl	%r13
	popl	%r12
	popl	%rbx
	ret

	.size	bicg, .-bicg
	.section	.note.GNU-stack,"",@progbits
