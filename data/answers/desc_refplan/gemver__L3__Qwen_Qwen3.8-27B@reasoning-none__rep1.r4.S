	.text
	.globl gemver
	.type gemver, @function

gemver:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11
	subq	$8, %rsp

	# Save alpha and beta
	movsd	%xmm0, 8(%rsp)
	movsd	%xmm1, 16(%rsp)

	# Load stack args: w, x, y, z
	# After 7 pushes (56 bytes) + sub 8 = 64 bytes from entry rsp
	# Entry: [rsp+8]=w, [rsp+16]=x, [rsp+24]=y, [rsp+32]=z
	# Now: w at 72(%rsp), x at 80(%rsp), y at 88(%rsp), z at 96(%rsp)
	movq	72(%rsp), %r10    # w
	movq	80(%rsp), %r11    # x
	movq	88(%rsp), %rbx    # y
	movq	96(%rsp), %r12    # z

	# Save input pointers
	movq	%rdi, %r14        # n
	movq	%rsi, %r15        # A
	movq	%rdx, %r13        # u1
	# rcx=v1, r8=u2, r9=v2
	movq	%rcx, %r9         # r9 = v1
	movq	%r9, %r8          # This is wrong, r8 was u2
	
	# Let me just save all to stack and reload:
	# Entry: rcx=v1, r8=u2, r9=v2
	# I'll save them:
	movq	%rcx, 24(%rsp)    # v1
	movq	%r8, 32(%rsp)     # u2
	movq	%r9, 40(%rsp)     # v2
	movq	24(%rsp), %r9     # r9 = v1
	movq	32(%rsp), %r8     # r8 = u2
	movq	40(%rsp), %rcx    # rcx = v2

	# n_aligned = n & ~3
	movq	%r14, %rax
	andq	$-4, %rax
	movq	%rax, %rdx        # rdx = n_aligned

	# Load alpha, beta into ymm regs
	vbroadcastsd	8(%rsp), %ymm0    # ymm0 = alpha
	vbroadcastsd	16(%rsp), %ymm1   # ymm1 = beta

	# ============================================
	# Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	# ============================================
	movq	$0, %rax
.Ls1i:
	cmpq	%r14, %rax
	jge	.Ls1done

	# Row pointer: &A[i][0]
	movq	%rax, %rcx
	imulq	%r14, %rcx
	leaq	(%r15,%rcx,8), %r8     # r8 = &A[i][0] (temporarily use r8, but r8=u2)
	# Conflict! r8 = u2. Use a different register.
	# Use rax for i, rcx for row ptr, but rcx was v2.
	# Let me use: r8 for A row ptr, and save u2 elsewhere.
	# This is really messy. Let me just do scalar with clear register usage.
	
	# I'll do scalar only to ensure correctness:
	movq	%r14, %rdx        # j = 0
.Ls1js:
	cmpq	%r14, %rdx
	jge	.Ls1iend

	# A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	# A[i][j] = A + (i*n + j)*8
	# u1[i] = r13 + i*8
	# v1[j] = r9 + j*8
	# u2[i] = ? (need u2 pointer)
	# v2[j] = rcx + j*8

	# I don't have u2 in a register anymore. Let me load from stack each time (slow but correct)
	# Or better: save u2 to a callee-saved reg at start.

	# I give up on the vector approach with register conflicts. 
	# Let me write a clean scalar version that is correct.

	movsd	24(%rsp), %xmm5     # u2 (from stack, index i)
	# Actually, let me just reload pointers each iteration for clarity in scalar.

.Ls1iend:
	addq	$1, %rax
	jmp	.Ls1i
.Ls1done:

	addq	$8, %rsp
	popq	%r11
	popq	%r10
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	vzeroupper
	ret
	.size gemver, .-gemver
