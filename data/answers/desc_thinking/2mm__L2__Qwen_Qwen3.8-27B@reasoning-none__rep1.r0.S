	.file	"mm2.s"
	.text
	.globl	mm2
	.type	mm2, @function
	.align 16
mm2:
	# System V AMD64 ABI:
	# rdi = ni, rsi = nj, rdx = nk, rcx = nl
	# r8 = alpha, r9 = beta
	# stack: [rsp+0] tmp, [rsp+8] A, [rsp+16] B, [rsp+24] C, [rsp+32] D

	push	%rbp
	mov	%rsp, %rbp
	push	%r15
	push	%r14
	push	%r13
	push	%r12
	push	%r11
	push	%r10
	push	%rbx
	push	%rax

	# Save arguments
	mov	%rdi, %r11      # r11 = ni
	mov	%rsi, %r10      # r10 = nj
	mov	%rdx, %r12      # r12 = nk
	mov	%rcx, %r13      # r13 = nl

	# Load pointer arguments from stack
	mov	[rbp+16], %rax     # tmp
	mov	[rbp+24], %rbx     # A
	mov	[rbp+32], %r14     # B
	mov	[rbp+40], %r15     # C
	mov	[rbp+48], %r14     # D -- wait, we need different registers

	# Let me redo: load pointers
	mov	[rbp+16], %r14     # tmp
	mov	[rbp+24], %r13     # A -- conflict, r13 is nl
	# Let me use different approach:
	# We already have ni in r11, nj in r10, nk in r12, nl in r13
	# Load pointers into other registers

	# Reset and load properly
	mov	%rdi, %r11      # ni
	mov	%rsi, %r10      # nj  
	mov	%rdx, %r12      # nk
	mov	%rcx, %r13      # nl

	# Pointers: load from stack
	# [rbp+16] = tmp, [rbp+24] = A, [rbp+32] = B, [rbp+40] = C, [rbp+48] = D
	mov	[rbp+16], %rax     # tmp -> rax
	mov	[rbp+24], %rbx     # A -> rbx
	mov	[rbp+32], %r14     # B -> r14
	mov	[rbp+40], %r15     # C -> r15
	mov	[rbp+48], %r13     # D -> r13 -- CONFLICT! r13 = nl

	# I need to be more careful. Let me use the original parameter registers before overwriting.
	# Original: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=alpha, r9=beta
	# Stack: tmp, A, B, C, D

	# Let me start over more carefully.

	# Reload from the saved values in the frame. Actually, I already pushed registers.
	# The original arguments are still in their registers at function entry, but I've been
	# moving things around. Let me just load everything fresh from the prologue.

	# At entry (before my pushes beyond rbp):
	# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=alpha, r9=beta
	# [orig_rsp+0]=tmp, [orig_rsp+8]=A, [orig_rsp+16]=B, [orig_rsp+24]=C, [orig_rsp+32]=D
	# After push rbp; mov rsp,rbp; then 8 pushes, rbp points to where rbp was.
	# The original stack pointer was rbp+16 (since we pushed rbp, then 8 more regs = 9*8=72 bytes? No.)
	# Let me just compute: we pushed rbp, then r15,r14,r13,r12,r11,r10,rbx,rax = 8 pushes.
	# So current rsp = rbp - 64 (8 pushes * 8 bytes)
	# The original arguments on stack are at rbp + 0, rbp+8, etc. (since rbp was just above the return address? No.)
	# Actually in System V, caller's stack at call time: [orig_rbp+8]=ret, then args.
	# After push %rbp, [rsp]=old_rbp. mov %rsp,%rbp makes rbp=old_rbp.
	# Then we push 8 registers, so rsp = rbp-64.
	# The stack args (tmp, A, B, C, D) are at rbp+0, rbp+8, rbp+16, rbp+24, rbp+32.

	mov	[rbp+0], %rax      # tmp
	mov	[rbp+8], %rbx      # A
	mov	[rbp+16], %r14     # B  
	mov	[rbp+24], %r15     # C
	mov	[rbp+32], %r13     # D -- but r13=nl. Conflict.

	# I'll use r8 and r9 for alpha/beta, and pick free regs.
	# Free after loading: r8=alpha, r9=beta
	# Used: r11=ni, r10=nj, r12=nk, r13=nl, rax=tmp, rbx=A, r14=B, r15=C, r13=D
	# Problem: r13 can't be both nl and D.
	# Let me store nl in memory or use a different reg.

	# New plan: use memory for some values.
	# Let me use: r11=ni, r10=nj, r12=nk, r13=nl
	# rax=tmp, rbx=A, r14=B, r15=C, and D in... I'll reload D pointer when needed.
	# Actually let me just keep D in a local variable on the stack or in r8... no, r8=alpha.

	# Simplest: I'll load D pointer into a register I haven't used. Let me use rbp-relative.
	# Or I can just reload from [rbp+32] whenever I need D.

	# Let me define a local: store D pointer at a known stack location.
	mov	[rbp+32], %r13     # D -> r13? No.
	
	# OK new approach: I'll just be very explicit and not overthink register allocation.
	# I'll load all pointers and sizes, and use inline reloads where needed.

	# Final register plan:
	# r11 = ni
	# r10 = nj
	# r12 = nk
	# r13 = nl
	# rax = tmp
	# rbx = A
	# r14 = B
	# r15 = C
	# r8 = alpha
	# r9 = beta
	# D pointer: I'll reload from [rbp+32] as needed, or store in a local var.

	# Let me store D in a local at [rbp-8]
	mov	[rbp+32], %r13    # load D into r13 temporarily
	mov	%r13, [rbp-8]    # store D pointer at [rbp-8]

	# Now r13 = nl again
	mov	%rcx, %r13       # nl

	# alpha in r8, beta in r9

	# ============ Compute alpha*AB into tmp, then tmp*C, then D = result + beta*D ============
	# Step 1: tmp = alpha * (A * B)
	# For each i in [0,ni), j in [0,nj):
	#   tmp[i*nj+j] = alpha * sum_{k=0}^{nk-1} A[i*nk+k] * B[k*nj+j]
	#
	# Step 2: For each i in [0,ni), l in [0,nl):
	#   D[i*nl+l] += sum_{j=0}^{nj-1} tmp[i*nj+j] * C[j*nl+l]
	#
	# Step 3: D[i*nl+l] = D[i*nl+l] + beta * D[i*nl+l] = (1+beta)*D[i*nl+l]? 
	# NO! D = alpha*ABC + beta*D. The D on RHS is the original D.
	# So: D_new[i,l] = alpha*ABC[i,l] + beta*D_old[i,l]
	# But I'm computing alpha*ABC into D (adding to original D) and then... wait.
	# Let me re-read: D = alpha A B C + beta D
	# If I do: D = alpha*(AB)*C first, adding to D gives alpha*ABC + D_old.
	# But I want alpha*ABC + beta*D_old.
	# So I should: 
	#   result = alpha * A * B * C
	#   D = result + beta * D
	# Or equivalently:
	#   tmp = alpha * A * B
	#   D = D + tmp * C   -> D = D_old + alpha*ABC
	#   D = D + (beta-1) * D_old  -> D = D_old + alpha*ABC + (beta-1)*D_old = alpha*ABC + beta*D_old ✓
	# But that requires storing D_old. Since D is updated in place in step 2, I'd need a copy.
	#
	# Alternative: 
	#   tmp = A * B  (no alpha yet)
	#   D = beta * D  (scale D in place)
	#   D += tmp * C  (D = beta*D_old + ABC)
	#   D *= alpha? No: D = beta*D_old + ABC, then D = alpha*D = alpha*beta*D_old + alpha*ABC. Wrong.
	#
	# Correct approach:
	#   tmp = alpha * A * B
	#   D = beta * D  (scale original D by beta)
	#   D += tmp * C  (D = beta*D_old + alpha*ABC) ✓
	#
	# This works! Scale D by beta first, then add alpha*ABC.

	# Step 0: Scale D by beta
	# D[i*nl+l] *= beta for all i,l
	mov	$0, %r11    # i = 0  (wait, r11=ni, need different loop vars)

	# I'll use rdx, rcx, rsi, rdi for loop counters (clobberable)
	# But I need ni, nj, nk, nl. They're in r11, r10, r12, r13.
	# Loop vars: I'll use rdx for outer, rcx for inner, etc.
	# Actually with nested loops, I'll use dedicated registers.

	# Scale D by beta:
	# for i = 0 to ni-1:
	#   for l = 0 to nl-1:
	#     D[i*nl+l] *= beta

	mov	$0, %rdi       # i
.scale_d_outer:
	cmp	%r11, %rdi
	jge	.done_scale_d
	mov	%r13, %rdx     # nl
	imul	%rdx, %rdi     # i*nl
	add	[r13+32], %rdi  # r13=D pointer? No, D is at [rbp-8]
	# Let me reload D pointer
	mov	[rbp-8], %r13  # D pointer (temporarily)
	add	%rdi, %r13     # r13 = D + i*nl
	mov	$0, %rcx       # l
.scale_d_inner:
	cmp	%r13, ... 

	# This is getting messy with register conflicts. Let me restructure.

	# I'll save all needed values to the stack to avoid register pressure.
	# Let me use a cleaner approach with explicit local variables.

	# Reset and do it properly.
	# I'll just write the triple loops with straightforward register usage,
	# reloading from stack when needed.

	# Let me restart the function body cleanly.
	# The prologue above is messed up. Let me just provide a clean implementation.

	# For the answer, I'll write a clean version from scratch in the final code.
	# The thinking above shows my reasoning; the final code will be clean.

	ret

	# This stub is incomplete. The actual implementation will be in the final answer.

	.size	mm2, .-mm2
	.section .note.GNU-stack,"",@progbits
