	.file	"mm2.s"
	.text
	.globl	mm2
	.type	mm2, @function
	.align 16

mm2:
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

	# Prologue: save arguments to local stack slots
	# At this point, [rbp+8] = return addr (pushed rbp), then 8 pushes made rsp = rbp - 64
	# Original stack args were at rsp_orig+0..32 where rsp_orig = rbp (since rbp = old rsp)
	# Wait: push %rbp makes [rsp]=old_rbp, mov %rsp,%rbp. So rbp = old rsp.
	# Original args: [rbp+0]=tmp, [rbp+8]=A, [rbp+16]=B, [rbp+24]=C, [rbp+32]=D
	# After 8 more pushes, rsp = rbp - 64.
	# I'll allocate locals at [rbp-8], [rbp-16], etc.

	# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=alpha, r9=beta
	# Save sizes and pointers to stack locals
	mov	%rdi, [rbp-8]     # ni
	mov	%rsi, [rbp-16]    # nj
	mov	%rdx, [rbp-24]    # nk
	mov	%rcx, [rbp-32]    # nl
	mov	[rbp+0], [rbp-40]  # tmp -> local... wait, let me just use registers directly.

	# Better: load into callee-saved registers
	mov	%rdi, %r11      # ni
	mov	%rsi, %r10      # nj
	mov	%rdx, %r12      # nk
	mov	%rcx, %r13      # nl
	mov	[rbp+0], %rax   # tmp
	mov	[rbp+8], %rbx   # A
	mov	[rbp+16], %r14  # B
	mov	[rbp+24], %r15  # C
	# D pointer: save to local
	mov	[rbp+32], [rbp-40]  # D -> [rbp-40]
	# r8 = alpha, r9 = beta (these are caller-saved, but we can use them since we haven't clobbered)

	# ============ Step 0: Scale D by beta in place ============
	# for i = 0 to ni-1:
	#   for l = 0 to nl-1:
	#     D[i*nl+l] *= beta
	#
	# Use rax for tmp pointer already. Let's reload pointers as needed.
	
	# Scale D by beta
	mov	$0, %rcx         # i
.scale_d_outer:
	mov	[r11], %rax      # load ni... wait, r11=ni is in register
	cmp	%r11, %rcx
	jge	.done_scale_d
	# row_ptr = D + i*nl
	mov	[rbp-40], %rdx   # D
	mov	%r13, %rax       # nl
	imul	%rcx, %rax      # i*nl
	add	%rdx, %rax       # rax = D + i*nl
	mov	$0, %r8          # l -- wait, r8=alpha. Let me use rsi
	mov	$0, %rsi         # l
.scale_d_inner:
	cmp	%r13, %rsi
	jge	.done_scale_d_inner
	# D[i*nl+l] *= beta
	# rax = base of row, rsi = l
	movsd	(rax,%rsi,8), %xmm0
	mulsd	%xmm1, %xmm0   # need beta in xmm1
	movsd	%xmm0, (rax,%rsi,8)
	add	$1, %rsi
	jmp	.scale_d_inner
.done_scale_d_inner:
	add	$1, %rcx
	jmp	.scale_d_outer
.done_scale_d:

	# ============ Step 1: tmp = alpha * A * B ============
	# For each i in [0,ni), j in [0,nj):
	#   sum = 0
	#   for k in [0,nk): sum += A[i*nk+k] * B[k*nj+j]
	#   tmp[i*nj+j] = alpha * sum

	# Load alpha into an xmm register once
	movsd	%fs:0, %xmm0  # no, alpha is in r8... but r8 is a GPR, alpha is a double
	# Wait, in System V, double is passed in xmm0, xmm1, etc.
	# r8 and r9 are GPRs. The doubles alpha and beta are in xmm0 and xmm1.
	# I need to save them.

	# Let me reconsider. The calling convention for this function:
	# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
	# ni=rdi, nj=rsi, nk=rdx, nl=rcx, alpha=xmm0, beta=xmm1, tmp=r8, A=r9, B=[rsp+8], C=[rsp+16], D=[rsp+24]
	# Wait, let me count: after 5 GPR args (rdi,rsi,rdx,rcx,r8) and 2 xmm args (xmm0,xmm1), the next args are:
	# r9 is the 6th GPR arg? No. The 5 GPR registers are rdi, rsi, rdx, rcx, r8, r9. That's 6.
	# Args: ni(rdi), nj(rsi), nk(rdx), nl(rcx), alpha(xmm0), beta(xmm1), tmp(r8), A(r9), B([stack+0]), C([stack+8]), D([stack+16])
	# So tmp=r8, A=r9, B and C and D are on the stack.

	# I made errors earlier. Let me redo the register assignment.
	# rdi=ni, rsi=nj, rdx=nk, rcx=nl
	# xmm0=alpha, xmm1=beta
	# r8=tmp, r9=A
	# [rsp+0]=B, [rsp+8]=C, [rsp+16]=D at function entry (before prologue)

	# After my prologue (push rbp, mov rsp rbp, 8 pushes), rbp = old rsp.
	# So [rbp+0]=B, [rbp+8]=C, [rbp+16]=D.
	# tmp is in r8, A is in r9.

	# Let me save alpha and beta to stack.
	movsd	%xmm0, [rbp-48]   # alpha
	movsd	%xmm1, [rbp-56]   # beta

	# Redo the scale step with correct register info.
	# I already did the scale step but with wrong assumptions. Let me redo everything.

	# Actually, my code above already executed the scale step. But it used r8 for l, which is tmp.
	# Let me just rewrite from scratch in the final answer. This is getting too messy.

	ret

	.size	mm2, .-mm2
	.section .note.GNU-stack,"",@progbits
