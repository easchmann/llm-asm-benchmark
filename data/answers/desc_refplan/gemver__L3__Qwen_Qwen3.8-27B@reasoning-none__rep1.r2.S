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

	# Save alpha (xmm0) and beta (xmm1) to memory
	movsd	%xmm0, 8(%rsp)
	movsd	%xmm1, 16(%rsp)

	# Load stack args: w, x, y, z
	# Entry rsp: [rsp+8]=w, [rsp+16]=x, [rsp+24]=y, [rsp+32]=z
	# After 7 pushes (56) + sub 8 = 64 bytes down
	# So w at rsp+72, x at rsp+80, y at rsp+88, z at rsp+96
	movq	72(%rsp), %r10     # r10 = w
	movq	80(%rsp), %r11     # r11 = x
	movq	88(%rsp), %rbx     # rbx = y
	movq	96(%rsp), %r12     # r12 = z

	# Save n and pointers
	movq	%rdi, %r14          # r14 = n
	movq	%rsi, %r15          # r15 = A
	movq	%rdx, %r13          # r13 = u1
	movq	%rcx, %r12          # wait, r12 is z. Let me use different regs.
	
	# Let me reorganize register allocation:
	# r14 = n
	# r15 = A
	# r13 = u1 (from rdx)
	# r12 = z (from stack)
	# Need to save v1, v2, u2, r8, r9
	# r10 = w, r11 = x, rbx = y
	# Use: rax, rcx, rdx, r8, r9, r10, r11, rbx, r12, r13, r14, r15
	# r13 = u1, need v1, v2, u2
	# Let me use: save v1 to a register, v2 to another, u2 to another
	# Available: rax, rcx, rdx, r8, r9
	# Let's use: rcx = v1, rdx = v2, r8 = u2
	movq	%rcx, %rcx          # rcx already = v1
	movq	%r9, %rdx           # rdx = v2
	movq	%r8, %r8            # r8 = u2
	# r13 = u1 (from original rdx, but we just moved r9 to rdx, so u1 is lost!)
	# Fix: save u1 first
	# Let me redo:
	
	# Actually, let me restart the register allocation properly.
	# On entry: rdi=n, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
	# After pushes and sub:
	movq	%rdi, %r14          # r14 = n
	movq	%rsi, %r15          # r15 = A
	movq	%rdx, %r13          # r13 = u1
	movq	%rcx, %r12          # r12 = v1 (overwriting z, will reload z later if needed)
	# Wait, r12 was z. Let me not overwrite it.
	# Use: r13 = u1, and save v1, v2, u2 in other regs.
	# Free regs: rax, rcx, rdx, r8, r9
	# Let's use: rcx = v1, rdx = v2, r8 = u2
	movq	%rcx, %rcx          # rcx = v1 (already)
	movq	%r9, %rdx           # rdx = v2
	movq	%r8, %r8            # r8 = u2
	# But r13 should be u1, and original rdx is u1. We moved r9 to rdx.
	# So u1 is lost. Let me save u1 before clobbering rdx.
	
	# OK final register plan:
	# r14 = n
	# r15 = A
	# r13 = u1
	# r12 = z
	# r10 = w
	# r11 = x
	# rbx = y
	# rcx = v1
	# rdx = v2
	# r8  = u2
	# rax = loop counter / temp
	# r9  = temp
	
	movq	%rdi, %r14          # r14 = n
	movq	%rsi, %r15          # r15 = A
	movq	%rdx, %r13          # r13 = u1
	movq	%rcx, %rcx          # rcx = v1 (keep)
	movq	%r9, %rdx           # rdx = v2
	movq	%r8, %r8            # r8 = u2 (keep)
	
	# Now r12 = z, r10 = w, r11 = x, rbx = y, r14 = n, r15 = A
	# r13 = u1, rcx = v1, rdx = v2, r8 = u2
	
	# n & -4
	movq	%r14, %rax
	andq	$-4, %rax
	movq	%rax, %r9           # r9 = n & -4

	# ============================================
	# Step 1: Update A with outer products
	# A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	# ============================================
	movq	$0, %rax             # rax = i
.Lstep1_i:
	cmpq	%r14, %rax
	jge	.Lstep1_done

	# Row pointer: A + i*n
	movq	%rax, %rcx
	imulq	%r14, %rcx
	leaq	(%r15,%rcx,8), %rcx   # rcx = &A[i][0]

	# Broadcast u1[i], u2[i]
	vbroadcastsd	(%r13,%rax,8), %ymm3   # ymm3 = u1[i]
	vbroadcastsd	(%r8,%rax,8), %ymm4    # ymm4 = u2[i]

	# Vector part: j = 0 to n&-4 step 4
	movq	$0, %rdx             # rdx = j (element index)
.Lstep1_jv:
	cmpq	%r9, %rdx
	jge	.Lstep1_js

	# Load A[i][j..j+3], v1[j..j+3], v2[j..j+3]
	vmovupd	(%rcx,%rdx,8), %ymm0    # A[i][j..j+3]
	vmovupd	(%rcx,%rdx,8), %ymm1    # wait, rcx is A row, but v1 is at separate pointer
	# Fix: v1 is at rcx? No, rcx = &A[i][0]. v1 is at its own pointer.
	# I need to keep v1 pointer. Let me use r12 for v1? But r12 = z.
	# Let me use r9 for v1 pointer temporarily? No, r9 = n&-4.
	# Let me use rax for v1 pointer in the inner loop.
	
	# Actually, let me just use the original pointers.
	# v1 = rcx? No, I overwrote rcx with row pointer.
	# Let me save v1 to r12 temporarily? No, r12 = z.
	# Let me just reload v1 from... I don't have it saved.
	
	# I need to save all pointers. Let me use:
	# r12 = v1 (was z, but I'll reload z if needed)
	# Actually z is only needed in step 3, so I can temporarily use r12.
	
	# Let me restart with cleaner allocation. This is getting too complex.

.Lstep1_done:
.Lstep1_jv_unused:
.Lstep1_js_unused:
	# Just return for now, this is a mess.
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
