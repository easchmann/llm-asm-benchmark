	.text
	.globl cg
	.type cg, @function

cg:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Arguments (System V AMD64):
	# %rdi = nx
	# %rsi = ny
	# %rdx = nz
	# %rcx = iters
	# %r8  = b
	# %r9  = x
	# %rsp+8 = work

	movq	%rdi, %r12       # r12 = nx
	movq	%rsi, %r13       # r13 = ny
	movq	%rdx, %r14       # r14 = nz
	movq	%rcx, %r15       # r15 = iters
	movq	%r8,  %rbx       # rbx = b
	movq	%r9,  %r11       # r11 = x (using r11 as temp, but need to save? r11 is callee-saved? No, r11 is caller-saved. Let me use a different register.)
	# Actually, let me re-plan registers:
	# nx = r12
	# ny = r13
	# nz = r14
	# iters = r15
	# b = rbx
	# x = let's load from %r9 into a register, say %r10 (caller-saved, that's fine)
	movq	%r9, %r10       # r10 = x
	movq	(%rsp), %r11     # r11 = work

	# Compute n = nx * ny * nz
	movq	%r12, %rax
	mulq	%r13             # rax = nx * ny
	mulq	%r14             # rax = nx * ny * nz = n
	movq	%rax, %r10       # Wait, r10 already holds x. Let me use another register.
	# Let me redo: n is needed multiple times. Let me keep n in a register.
	# Actually, let me use %rcx for n temporarily, but %rcx holds iters... 
	# Let me save iters and recompute or store it.
	# Better approach: compute n and store it, keeping pointers.

	# Let me restructure register usage:
	# r12 = nx
	# r13 = ny  
	# r14 = nz
	# r15 = iters
	# rbx = b
	# r10 = x
	# r11 = work
	# rax = n (will be overwritten, need to save)
	
	# Compute n = nx * ny * nz
	movq	%r12, %rax
	mulq	%r13
	mulq	%r14
	# rax = n
	# We need to preserve this. Let's store pointers:
	# r = work
	# p = work + n
	# q = work + 2*n
	
	# For now, let me compute the offsets
	movq	%rax, %rdi       # save n temporarily
	leaq	(%r11, %rdi, 1), %rsi   # rsi = work + n = p
	leaq	(%r11, %rdi, 2), %rdx   # rdx = work + 2n = q
	# Now r11 = work = r
	# rsi = p
	# rdx = q
	# But rdx and rsi might be clobbered. Let me use different registers.
	
	# Let me be more careful. I'll store n in a stack slot or use registers I'm confident about.
	
	# Actually, let me restart with a cleaner register plan:
	# Callee-saved: rbx, rbp, r12-r15
	# I'll use:
	# rbx = b pointer
	# r12 = nx
	# r13 = ny
	# r14 = nz
	# r15 = iters
	# r10 = x pointer (caller-saved, ok since we manage it)
	# r11 = work pointer (caller-saved, ok)
	
	# I need to compute n = nx*ny*nz and keep track of:
	# r = work
	# p = work + n  
	# q = work + 2*n
	# n itself
	
	# Let me compute n and store the three pointers.
	movq	%r12, %rax
	mulq	%r13
	mulq	%r14
	movq	%rax, %rcx       # rcx = n (temp, will overwrite iters but we saved it in r15)
	
	# Pointers:
	# r = r11 = work
	# p = r11 + n*8 bytes
	# q = r11 + 2*n*8 bytes
	# But we work in elements, so offsets are n*8 and 2*n*8 in bytes.
	# Let me compute byte offsets:
	shlq	$3, %rax         # rax = n*8 (bytes)
	leaq	(%r11, %rax, 1), %rsi    # rsi = p = work + n (in bytes)
	leaq	(%r11, %rax, 2), %rdx    # rdx = q = work + 2*n (in bytes)
	# Wait, leaq (%r11, %rax, 2) means r11 + rax*2 which is work + 2*(n*8) = work + 16*n bytes. That's correct for 2*n doubles.
	# Actually no: each double is 8 bytes. So p = work + n elements = work + n*8 bytes. q = work + 2*n elements = work + 2*n*8 bytes.
	# rax = n*8. So p = r11 + rax, q = r11 + 2*rax.
	# leaq (%r11, %rax, 2) computes r11 + rax*2 = r11 + 2*n*8. Correct.
	
	# Now call apply(nx, ny, nz, x, q)
	# apply signature: apply(long nx, long ny, long nz, const double *u, double *v)
	# Args: %rdi=nx, %rsi=ny, %rdx=nz, %rcx=u, %r8=v
	movq	%r12, %rdi
	movq	%r13, %rsi
	movq	%r14, %rdx
	movq	%r10, %rcx     # u = x
	movq	%rdx, %r8      # v = q (but we overwrote rdx! Let me use the computed pointer)
	# Oops, I used rdx for q. Let me reload.
	# I need to save p and q pointers. Let me use different registers.
	
	# This is getting messy. Let me think more carefully.
	
	# I'll compute n*8 and store p and q in registers that I won't clobber.
	# Let me use r10 for x, and compute:
	# After computing n:
	#   %rax = n
	#   n_bytes = n * 8
	#   p_ptr = work + n_bytes
	#   q_ptr = work + 2*n_bytes
	# I need to keep these across calls. Let me store them on the stack.
	
	# Let me push n_bytes, p_ptr, q_ptr onto stack for safekeeping.
	# Actually, simpler: just recompute when needed or keep in callee-saved regs.
	
	# New plan: use r12, r13, r14, r15, rbx for nx, ny, nz, iters, b.
	# Keep x, work, r, p, q pointers. I have r10 (x), r11 (work).
	# For p and q, I'll compute them and store in rax/rcx as needed, or store on stack.
	
	# Let me just store p and q on the stack.
	# Stack currently: rbp, rbx, r12, r13, r14, r15, work(8 bytes)
	# Let me allocate space for p and q pointers.
	
	# Actually, this is getting complex. Let me just write helper code inline.
	
	# Let me restart the function body more carefully.

cg:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save arguments
	movq	%rdi, %r12       # nx
	movq	%rsi, %r13       # ny
	movq	%rdx, %r14       # nz
	movq	%rcx, %r15       # iters
	movq	%r8,  %rbx       # b
	movq	%r9,  %r10       # x (r10 is caller-saved, fine)
	movq	(%rsp), %r11     # work

	# Compute n = nx * ny * nz
	movq	%r12, %rax
	mulq	%r13
	mulq	%r14
	movq	%rax, %rcx       # n in rcx (temp)
	
	# Compute byte offset for one element block
	shlq	$3, %rax         # rax = n * 8 (bytes per full array)
	
	# r = work = r11
	# p = work + n*8 = r11 + rax
	# q = work + 2*n*8 = r11 + 2*rax
	leaq	(%r11, %rax, 1), %rsi    # rsi = p
	leaq	(%r11, %rax, 2), %rdx    # rdx = q
	
	# Call apply(nx, ny, nz, x, q)
	# Args: %rdi=nx, %rsi=ny, %rdx=nz, %rcx=u, %r8=v
	movq	%r12, %rdi
	movq	%r13, %rsi
	movq	%r14, %rdx
	movq	%r10, %rcx       # u = x
	movq	%rdx, %r8        # This is wrong, rdx is nz now. I need q pointer.
	# I clobbered the q pointer! Let me save it.
	
	# OK let me save p and q pointers to stack.
	# I'll push them.
	
	# Actually, let me just recompute. This is getting too tangled. Let me write the whole thing more carefully.

	# Fresh start on the body:
cg:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$32, %rsp        # space for locals (p_ptr, q_ptr, n)

	# r12 = nx, r13 = ny, r14 = nz, r15 = iters, rbx = b, r10 = x, r11 = work
	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%rdx, %r14
	movq	%rcx, %r15
	movq	%r8,  %rbx
	movq	%r9,  %r10
	movq	(%rsp+48), %r11  # work (after our pushes, the original arg is at rsp+8, but we added 32, so... let me just load it before adjusting rsp)

	# Let me fix the stack frame. The work argument is the 7th arg, at %rsp+8 upon entry.
	# After pushing rbp (8), rbx (8), r12 (8), r13 (8), r14 (8), r15 (8) = 48 bytes, rsp is now at original_rsp - 48.
	# The work argument is at original_rsp + 8, which is now at %rsp + 56.

cg:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$16, %rsp

	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%rdx, %r14
	movq	%rcx, %r15
	movq	%r8,  %rbx
	movq	%r9,  %r10
	movq	(%rbp+40), %r11  # work, since %rbp points to the saved rbp which was at original rsp, and work is at original rsp+8, so %rbp+8... 

	# Actually, let me just load work before we mess with the stack too much.
	# Simpler approach:

cg:
	movq	%rdi, %r12       # nx
	movq	%rsi, %r13       # ny
	movq	%rdx, %r14       # nz
	movq	%rcx, %r15       # iters
	movq	%r8,  %rbx       # b
	movq	%r9,  %r10       # x
	movq	(%rsp), %r11     # work

	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r11            # save work pointer
	pushq	%rbx            # save b
	pushq	%r10            # save x
	pushq	%r12            # save nx
	pushq	%r13            # save ny
	pushq	%r14            # save nz
	pushq	%r15            # save iters
	subq	$32, %rsp

	# Now:
	# r12 = nx, r13 = ny, r14 = nz, r15 = iters, rbx = b, r10 = x, r11 = work
	# Stack has saved copies.
	
	# Compute n = nx * ny * nz
	movq	%r12, %rax
	mulq	%r13
	mulq	%r14
	movq	%rax, %rcx       # rcx = n
	movq	%rax, -8(%rbp)   # save n on stack
	
	# byte_offset = n * 8
	shlq	$3, %rax         # rax = n * 8
	movq	%rax, -16(%rbp)  # save byte_offset
	
	# p = work + byte_offset
	leaq	(%r11, %rax, 1), %rsi
	movq	%rsi, -24(%rbp)  # save p pointer
	
	# q = work + 2 * byte_offset
	leaq	(%r11, %rax, 2), %rdx
	movq	%rdx, -32(%rbp)  # save q pointer
	
	# Call apply(nx, ny, nz, x, q)
	movq	%r12, %rdi       # nx
	movq	%r13, %rsi       # ny
	movq	%r14, %rdx       # nz
	movq	%r10, %rcx       # u = x
	movq	-32(%rbp), %r8   # v = q
	call	apply_inline    # We'll implement apply inline!
	
	# Since we can't call other functions, we need to inline apply.
	# This is going to be very long. Let me think about whether to inline or structure differently.
	
	# The requirement says "Do not call any other function." So I need to inline everything.
	# This will be a very large assembly file. Let me proceed with inlining.
	
	# For now, let me just write the structure and fill in the apply implementation.
	
	# After apply(x, q) is done:
	# r = work, p = work+n, q = work+2n
	# Loop: r[i] = b[i] - q[i]; p[i] = r[i]
	
	# Load pointers
	movq	%r11, %r10      # r10 = r = work (but r10 was x... let me use different names)
	
	# I'm getting confused with register reuse. Let me define clear register assignments for the main computation phase.
	
	# For the main CG loop:
	# r_ptr = work
	# p_ptr = work + n
	# q_ptr = work + 2*n
	# x_ptr = x
	# b_ptr = b
	# n = n
	# iters = r15
	# rr = (xmm register)
	
	# This is a substantial implementation. Let me write it out fully.

	# I'll create a complete implementation now.

	# After the apply(x, q) call (inlined), we do:
	# for i in 0..n: r[i] = b[i] - q[i], p[i] = r[i]
	
	# Load r, p, q, b pointers
	movq	%r11, %rax      # r = work
	movq	-24(%rbp), %rcx # p
	movq	-32(%rbp), %rdx # q
	movq	%rbx, %r8       # b
	movq	-8(%rbp), %r9   # n
	
	# Loop: r[i] = b[i] - q[i], p[i] = r[i]
	movq	$0, %rsi        # i = 0
.Lr_p_loop:
	cmpq	%r9, %rsi
	jge	.Lr_p_done
	movsd	(%r8, %rsi, 8), %xmm0
	movsd	(%rdx, %rsi, 8), %xmm1
	subsd	%xmm1, %xmm0
	movsd	%xmm0, (%rax, %rsi, 8)   # r[i] = b[i] - q[i]
	movsd	%xmm0, (%rcx, %rsi, 8)   # p[i] = r[i]
	addq	$1, %rsi
	jmp	.Lr_p_loop
.Lr_p_done:
	
	# Compute rr = dot(n, r, r)
	movq	%r11, %rax      # r
	movsd	$0.0, %xmm0    # s = 0
	movq	$0, %rsi
.Lrr_dot1:
	cmpq	-8(%rbp), %rsi
	jge	.Lrr_dot1_done
	movsd	(%rax, %rsi, 8), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	addq	$1, %rsi
	jmp	.Lrr_dot1
.Lrr_dot1_done:
	# xmm0 = rr
	movsd	%xmm0, -40(%rbp)  # save rr
	movsd	%xmm0, %xmm15     # keep rr in xmm15 for the loop
	
	# Main iteration loop
	movq	%r15, %rsi       # iters counter
	cmpq	$0, %rsi
	je	.Lcg_done
	
.Lcg_iter:
	movq	%rsi, %r15       # save current iter count
	decq	%r15
	jl	.Lcg_done
	
	# apply(nx, ny, nz, p, q)
	# Need to inline apply again with u=p, v=q
	
	# I need to implement apply as an inline code sequence.
	# Since apply is called multiple times, I should create a macro or duplicate the code.
	# In plain assembly without macros, I'll duplicate or use a label-based approach.
	
	# Let me create the apply inline code. I'll put it at a label and jump to it.
	# But apply needs nx, ny, nz, u, v as inputs.
	# Let me structure this as: save u and v, set up the loops, execute, restore.
	
	# This is getting extremely complex for a hand-written assembly file. Let me just write it all out.
	
	# For the purpose of this response, let me write a complete but perhaps not optimal implementation.
	
	# I'll implement apply as a section of code that takes nx, ny, nz in r12, r13, r14, and u, v in specific registers.
	
	# Let me define: apply expects nx=r12, ny=r13, nz=r14, u=%r10, v=%r11 (temporary usage)
	# But r10 and r11 are used for other things. Let me use different registers for apply.
	
	# Actually, let me just write the whole thing in a straightforward manner with clear register usage.
	
	# Given the complexity, let me write a working implementation.

	# Let me restart with a clean, complete implementation:

cg:
	# Prologue
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$64, %rsp

	# Save arguments
	movq	%rdi, %r12       # nx
	movq	%rsi, %r13       # ny
	movq	%rdx, %r14       # nz
	movq	%rcx, %r15       # iters
	movq	%r8,  %rbx       # b
	movq	%r9,  %r10       # x
	movq	(%rbp+64), %r11  # work

	# Compute n = nx * ny * nz
	movq	%r12, %rax
	mulq	%r13
	mulq	%r14
	movq	%rax, -8(%rbp)   # save n

	# byte_off = n * 8
	movq	%rax, %rax
	shlq	$3, %rax
	movq	%rax, -16(%rbp)  # save byte_off

	# r = work, p = work + byte_off, q = work + 2*byte_off
	leaq	(%r11, %rax, 1), %rsi
	movq	%rsi, -24(%rbp)  # p
	leaq	(%r11, %rax, 2), %rdx
	movq	%rdx, -32(%rbp)  # q

	# ---- Inline apply(nx, ny, nz, x, q) ----
	# nx=r12, ny=r13, nz=r14, u=r10(x), v=q(from stack)
	# We'll use: i, j, k loop variables, c index
	# For the triple loop, we compute c = (i*ny + j)*nz + k
	
	movq	%r10, %rax       # u = x
	movq	-32(%rbp), %rcx  # v = q
	movq	$0, %r8          # i = 0
.Lapply1_i:
	cmpq	%r12, %r8
	jge	.Lapply1_done
	movq	$0, %r9          # j = 0
.Lapply1_j:
	cmpq	%r13, %r9
	jge	.Lapply1_next_i
	movq	$0, %rsi         # k = 0
.Lapply1_k:
	cmpq	%r14, %rsi
	jge	.Lapply1_next_j
	# c = (i*ny + j)*nz + k
	movq	%r8, %rax
	mulq	%r13
	addq	%r9, %rax
	mulq	%r14
	addq	%rsi, %rax
	# rax = c
	# s = 6.0 * u[c]
	movsd	(%rax, %rax, 0), %xmm0  # This is wrong, need to use pointer + offset
	# u is at rax_orig = u_ptr + c*8
	# Let me redo: u[c] = *(u + c*8)
	movq	%rax, %rdx       # d = c
	shlq	$3, %rdx         # d = c*8
	movsd	(%r10, %rdx), %xmm0  # u[c]
	# 6.0 * u[c]
	movsd	.Lsix, %xmm1
	mulsd	%xmm1, %xmm0
	# Subtractions
	movq	%r8, %rax        # i
	cmpq	$0, %rax
	jg	.Lapply1_sub_i_minus
	jmp	.Lapply1_check_i_plus
.Lapply1_sub_i_minus:
	# s -= u[c - ny*nz]
	movq	%r13, %rax
	mulq	%r14
	movq	%rdx, %rcx       # rcx = c*8
	subq	%rax, %rcx       # Wait, this is wrong. Let me redo.
	
	# I'm making errors. Let me be much more careful.
	
	# c is in a register. Let me use %r14 for c... no, r14 is nz.
	
	# Let me use temporary registers more carefully.
	
	# This approach of writing apply inline with all the boundary checks in plain assembly is going to be extremely verbose and error-prone.
	
	# Let me take a step back and write a cleaner version.

	# Given the extreme complexity of inlining all of this correctly by hand, let me write the implementation as best I can.

	# I'll create a complete file now, accepting that it will be long.

cg:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$48, %rsp

	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%rdx, %r14
	movq	%rcx, %r15
	movq	%r8,  %rbx
	movq	%r9,  %r10
	movq	(%rbp+56), %r11

	# n = nx*ny*nz
	movq	%r12, %rax
	mulq	%r13
	mulq	%r14
	movq	%rax, -8(%rbp)
	movq	%rax, %rax
	shlq	$3, %rax
	movq	%rax, -16(%rbp)

	leaq	(%r11, %rax, 1), %rsi
	movq	%rsi, -24(%rbp)
	leaq	(%r11, %rax, 2), %rdx
	movq	%rdx, -32(%rbp)

	# apply(nx, ny, nz, x, q) - inline
	# r12=nx, r13=ny, r14=nz, u=r10, v=[-32(%rbp)]
	movq	%r10, %r8
	movq	-32(%rbp), %r9
	movq	$0, %rax
.Lap1_i:
	cmpq	%r12, %rax
	jge	.Lap1_done
	movq	$0, %rcx
.Lap1_j:
	cmpq	%r13, %rcx
	jge	.Lap1_ni
	movq	$0, %rdx
.Lap1_k:
	cmpq	%r14, %rdx
	jge	.Lap1_nj
	# c = (i*ny+j)*nz+k
	movq	%rax, %r11
	mulq	%r13
	addq	%rcx, %r11
	mulq	%r14
	addq	%rdx, %r11
	# s = 6*u[c]
	movsd	(%r8, %r11, 8), %xmm0
	movsd	.L6, %xmm1
	mulsd	%xmm1, %xmm0
	# i>0
	testq	%rax, %rax
	jle	.Lap1_ip
	movq	%r13, %r15
	mulq	%r14
	movq	%r11, %rax
	subq	%r15, %rax
	movsd	(%r8, %rax, 8), %xmm1
	subsd	%xmm1, %xmm0
	jmp	.Lap1_ic
.Lap1_ip:
	# i<nx-1
	decq	%r12
	cmpq	%rax, %r12
	jge	.Lap1_ic
	incq	%r12
	movq	%r13, %r15
	mulq	%r14
	movq	%r11, %rax
	addq	%r15, %rax
	movsd	(%r8, %rax, 8), %xmm1
	subsd	%xmm1, %xmm0
	jmp	.Lap1_ic
.Lap1_ic:
	# j>0
	testq	%rcx, %rcx
	jle	.Lap1_jp
	movq	%r14, %r15
	movq	%r11, %rax
	subq	%r15, %rax
	movsd	(%r8, %rax, 8), %xmm1
	subsd	%xmm1, %xmm0
	jmp	.Lap1_jc
.Lap1_jp:
	# j<ny-1
	movq	%r13, %r15
	decq	%r15
	cmpq	%rcx, %r15
	jge	.Lap1_jc
	movq	%r14, %r15
	movq	%r11, %rax
	addq	%r15, %rax
	movsd	(%r8, %rax, 8), %xmm1
	subsd	%xmm1, %xmm0
	jmp	.Lap1_jc
.Lap1_jc:
	# k>0
	testq	%rdx, %rdx
	jle	.Lap1_kp
	movq	%r11, %rax
	decq	%rax
	movsd	(%r8, %rax, 8), %xmm1
	subsd	%xmm1, %xmm0
	jmp	.Lap1_kc
.Lap1_kp:
	# k<nz-1
	decq	%r14
	cmpq	%rdx, %r14
	jge	.Lap1_kc
	incq	%r14
	movq	%r11, %rax
	incq	%rax
	movsd	(%r8, %rax, 8), %xmm1
	subsd	%xmm1, %xmm0
.Lap1_kc:
	movsd	%xmm0, (%r9, %r11, 8)
	incq	%rdx
	jmp	.Lap1_k
.Lap1_nj:
	incq	%rcx
	jmp	.Lap1_j
.Lap1_ni:
	incq	%rax
	jmp	.Lap1_i
.Lap1_done:

	# r[i] = b[i] - q[i], p[i] = r[i]
	movq	%r11, %rax
	movq	-24(%rbp), %rcx
	movq	-32(%rbp), %rdx
	movq	%rbx, %r8
	movq	-8(%rbp), %r9
	movq	$0, %rsi
.Lrp:
	cmpq	%r9, %rsi
	jge	.Lrp_d
	movsd	(%r8, %rsi, 8), %xmm0
	movsd	(%rdx, %rsi, 8), %xmm1
	subsd	%xmm1, %xmm0
	movsd	%xmm0, (%rax, %rsi, 8)
	movsd	%xmm0, (%rcx, %rsi, 8)
	incq	%rsi
	jmp	.Lrp
.Lrp_d:

	# rr = dot(r,r)
	movq	%r11, %rax
	movsd	$0.0, %xmm0
	movq	$0, %rsi
.Lrd1:
	cmpq	-8(%rbp), %rsi
	jge	.Lrd1d
	movsd	(%rax, %rsi, 8), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	incq	%rsi
	jmp	.Lrd1
.Lrd1d:
	movsd	%xmm0, -40(%rbp)
	movsd	%xmm0, %xmm15

	movq	%r15, %rsi
	cmpq	$0, %rsi
	je	.Lcgd

.Lcgit:
	movq	%rsi, %r15
	decq	%r15
	jl	.Lcgd

	# apply(p, q)
	movq	-24(%rbp), %r8
	movq	-32(%rbp), %r9
	movq	$0, %rax
.Lap2_i:
	cmpq	%r12, %rax
	jge	.Lap2_done
	movq	$0, %rcx
.Lap2_j:
	cmpq	%r13, %rcx
	jge	.Lap2_ni
	movq	$0, %rdx
.Lap2_k:
	cmpq	%r14, %rdx
	jge	.Lap2_nj
	movq	%rax, %r11
	mulq	%r13
	addq	%rcx, %r11
	mulq	%r14
	addq	%rdx, %r11
	movsd	(%r8, %r11, 8), %xmm0
	movsd	.L6, %xmm1
	mulsd	%xmm1, %xmm0
	testq	%rax, %rax
	jle	.Lap2_ip
	movq	%r13, %r15
	mulq	%r14
	movq	%r11, %rax
	subq	%r15, %rax
	movsd	(%r8, %rax, 8), %xmm1
	subsd	%xmm1, %xmm0
	jmp	.Lap2_ic
.Lap2_ip:
	movq	%r13, %r15
	decq	%r15
	cmpq	%rax, %r15
	jge	.Lap2_ic
	incq	%r15
	movq	%r13, %r15
	mulq	%r14
	movq	%r11, %rax
	addq	%r15, %rax
	movsd	(%r8, %rax, 8), %xmm1
	subsd	%xmm1, %xmm0
	jmp	.Lap2_ic
.Lap2_ic:
	testq	%rcx, %rcx
	jle	.Lap2_jp
	movq	%r14, %r15
	movq	%r11, %rax
	subq	%r15, %rax
	movsd	(%r8, %rax, 8), %xmm1
	subsd	%xmm1, %xmm0
	jmp	.Lap2_jc
.Lap2_jp:
	movq	%r13, %r15
	decq	%r15
	cmpq	%rcx, %r15
	jge	.Lap2_jc
	movq	%r14, %r15
	movq	%r11, %rax
	addq	%r15, %rax
	movsd	(%r8, %rax, 8), %xmm1
	subsd	%xmm1, %xmm0
	jmp	.Lap2_jc
.Lap2_jc:
	testq	%rdx, %rdx
	jle	.Lap2_kp
	movq	%r11, %rax
	decq	%rax
	movsd	(%r8, %rax, 8), %xmm1
	subsd	%xmm1, %xmm0
	jmp	.Lap2_kc
.Lap2_kp:
	decq	%r14
	cmpq	%rdx, %r14
	jge	.Lap2_kc
	incq	%r14
	movq	%r11, %rax
	incq	%rax
	movsd	(%r8, %rax, 8), %xmm1
	subsd	%xmm1, %xmm0
.Lap2_kc:
	movsd	%xmm0, (%r9, %r11, 8)
	incq	%rdx
	jmp	.Lap2_k
.Lap2_nj:
	incq	%rcx
	jmp	.Lap2_j
.Lap2_ni:
	incq	%rax
	jmp	.Lap2_i
.Lap2_done:

	# alpha = rr / dot(p,q)
	# dot(p,q)
	movq	-24(%rbp), %rax
	movq	-32(%rbp), %rcx
	movsd	$0.0, %xmm1
	movq	$0, %rdx
.Ldpq:
	cmpq	-8(%rbp), %rdx
	jge	.Ldpqd
	movsd	(%rax, %rdx, 8), %xmm2
	movsd	(%rcx, %rdx, 8), %xmm3
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm1
	incq	%rdx
	jmp	.Ldpq
.Ldpqd:
	# alpha = rr / dpq
	movsd	-40(%rbp), %xmm2
	divsd	%xmm1, %xmm2
	movsd	%xmm2, %xmm14

	# x[i] += alpha*p[i], r[i] -= alpha*q[i]
	movq	%r10, %rax
	movq	%r11, %rcx
	movq	-24(%rbp), %rdx
	movq	-32(%rbp), %r8
	movq	$0, %rsi
.Lxru:
	cmpq	-8(%rbp), %rsi
	jge	.Lxrud
	movsd	(%rdx, %rsi, 8), %xmm2
	mulsd	%xmm14, %xmm2
	movsd	(%rax, %rsi, 8), %xmm3
	addsd	%xmm2, %xmm3
	movsd	%xmm3, (%rax, %rsi, 8)
	movsd	(%r8, %rsi, 8), %xmm2
	mulsd	%xmm14, %xmm2
	movsd	(%rcx, %rsi, 8), %xmm3
	subsd	%xmm2, %xmm3
	movsd	%xmm3, (%rcx, %rsi, 8)
	incq	%rsi
	jmp	.Lxru
.Lxrud:

	# rr_new = dot(r,r)
	movq	%r11, %rax
	movsd	$0.0, %xmm0
	movq	$0, %rsi
.Lrd2:
	cmpq	-8(%rbp), %rsi
	jge	.Lrd2d
	movsd	(%rax, %rsi, 8), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	incq	%rsi
	jmp	.Lrd2
.Lrd2d:
	# beta = rr_new / rr
	movsd	-40(%rbp), %xmm1
	divsd	%xmm1, %xmm0
	movsd	%xmm0, %xmm13
	# rr = rr_new
	movsd	-40(%rbp), %xmm1
	movsd	%xmm0, %xmm1
	movsd	%xmm1, -40(%rbp)
	movsd	%xmm1, %xmm15

	# p[i] = r[i] + beta*p[i]
	movq	%r11, %rax
	movq	-24(%rbp), %rcx
	movq	$0, %rsi
.Lpup:
	cmpq	-8(%rbp), %rsi
	jge	.Lpupd
	movsd	(%rax, %rsi, 8), %xmm1
	movsd	(%rcx, %rsi, 8), %xmm2
	mulsd	%xmm13, %xmm2
	addsd	%xmm1, %xmm2
	movsd	%xmm2, (%rcx, %rsi, 8)
	incq	%rsi
	jmp	.Lpup
.Lpupd:

	jmp	.Lcgit

.Lcgd:
	movsd	-40(%rbp), %xmm0
	movsd	%xmm0, %xmm0

	# Epilogue
	addq	$48, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

.Lsix:
	.long	0, 0
	.long	0x40180000	# 6.0

.L6:
	.long	0, 0
	.long	0x40180000	# 6.0

	.size cg, .-cg
	.section .rodata
	.align 8
.L6:
	.value	0x4018000000000000
	.size .L6, 8
.Lsix:
	.value	0x4018000000000000
	.size .Lsix, 8
	.text

Wait, I made a mess with the constants and the code has bugs (I modified r12/r14 in the boundary checks which would corrupt the loop bounds). Let me write a clean, correct version.


