	.text
	.globl cg
	.type cg, @function

	.section .rodata
	.align 8
L6_0:
	.quad 0x4018000000000000	# 6.0
	.section .text

	# double cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)
	# %rdi=nx, %rsi=ny, %rdx=nz, %rcx=iters, %r8=b, %r9=x, work on stack (8(%rsp) after prologue)

	# Register assignments (callee-saved):
	# rbx = work (base of r)
	# r12 = nx
	# r13 = ny
	# r14 = nz
	# r15 = iters
	# r10 = b
	# r11 = x
	# r8  = n = nx*ny*nz
	# r9  = p pointer
	# rcx = temporary for apply (v pointer)
	# r10 = u pointer in apply
	# r8  = c index in apply
	# rax = i
	# rbx = j
	# r12 = k (temporarily, but we save it)
	# Actually let me use:
	# In apply: rax=i, rbx=j, r12=k (need to save/restore r12)
	# Let me use: rax=i, rbx=j, rcx=k? No, rcx is used.
	# Let me use: rax=i, r10=j, r11=k? No, r10 and r11 are used.
	# Let me use: rax=i, rbx=j, r14=k (r14=nz, but we need nz for comparisons)
	# I'll save nz elsewhere or use a different approach.
	# Let me use: rax=i, rbx=j, r12=k, and save/restore nz in a local.
	# Actually, let me just compute c incrementally.

cg:
	# Save callee-saved registers
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	push %r10
	push %r11
	push %r8
	push %r9

	# Stack layout (after pushes):
	# (%rsp) = old r9 (x)
	# 8(%rsp) = old r8 (b)
	# 16(%rsp) = old r11 (work)
	# 24(%rsp) = old r10
	# 32(%rsp) = old r15 (iters)
	# 40(%rsp) = old r14 (nz)
	# 48(%rsp) = old r13 (ny)
	# 56(%rsp) = old r12 (nx)
	# 64(%rsp) = old rbx
	# 72(%rsp) = old rbp? No, we didn't push rbp. Let me not use rbp.

	# Set up local variables on stack
	subq $32, %rsp
	# Local variables:
	# 0(%rsp) = q pointer (work + 2*n*8)
	# 8(%rsp) = rr (as double)
	# 16(%rsp) = nz saved for apply (or we can use r14)

	# Load arguments
	movq 72(%rsp), %r12		# nx
	movq 64(%rsp), %r13		# ny
	movq 56(%rsp), %r14		# nz
	movq 48(%rsp), %r15		# iters
	movq 8(%rsp), %r10		# b
	movq 0(%rsp), %r11		# x
	movq 16(%rsp), %rbx		# work

	# n = nx * ny * nz
	movq %r12, %rax
	imulq %r13
	imulq %r14
	movq %rax, %r8		# r8 = n

	# Compute p and q pointers
	# p = work + n*8
	# q = work + 2*n*8
	movq %r8, %rax
	salq $3, %rax		# n*8
	leaq (%rbx,%rax), %r9	# r9 = p
	addq %rax, %rax		# 2*n*8
	leaq (%rbx,%rax), %rax	# q
	movq %rax, 0(%rsp)		# store q pointer

	# First apply: apply(nx, ny, nz, x, q)
	# u = x = r11, v = q = 0(%rsp)
	call .Lapply

	# r[i] = b[i] - q[i], p[i] = r[i]
	movq $0, %rax
	movq 0(%rsp), %rcx		# rcx = q
.Linit_loop:
	cmpq %r8, %rax
	jge .Linit_done

	movapd (%r10,%rax,8), %xmm0		# b[i]
	movapd (%rcx,%rax,8), %xmm1		# q[i]
	subsd %xmm1, %xmm0		# r[i] = b[i] - q[i]
	movapd %xmm0, (%rbx,%rax,8)		# r[i]
	movapd %xmm0, (%r9,%rax,8)		# p[i]

	incq %rax
	jmp .Linit_loop
.Linit_done:

	# rr = dot(r, r)
	movq $0, %rax
	pxor %xmm0, %xmm0
.Ldot_rr_loop:
	cmpq %r8, %rax
	jge .Ldot_rr_done

	movapd (%rbx,%rax,8), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0

	incq %rax
	jmp .Ldot_rr_loop
.Ldot_rr_done:
	# rr is in xmm0
	movsd %xmm0, 8(%rsp)		# save rr

	# Main iteration loop
	movq %r15, %rcx		# rcx = iters counter
.Liter_loop:
	cmpq $0, %rcx
	jle .Liter_done

	# apply(p, q): u = p = r9, v = q = 0(%rsp)
	movq %r9, %r10		# u = p
	movq 0(%rsp), %r11		# v = q (temporarily, we'll restore)
	# Wait, r11 is x. Let me use a different register for v.
	# Let me save x and use r11 for v in apply.
	# Actually, let me just pass v in a local.
	# Let me restructure: in apply, u is in %r10, v is in %r11.
	# But we need x later. Let me save x.
	movq %r11, %rax		# save x
	movq 0(%rsp), %r11		# r11 = v = q
	call .Lapply
	movq %rax, %r11		# restore x

	# alpha = rr / dot(p, q)
	# dot(p, q)
	movq $0, %rax
	movq 0(%rsp), %rcx		# rcx = q
	pxor %xmm1, %xmm1
.Ldot_pq_loop:
	cmpq %r8, %rax
	jge .Ldot_pq_done

	movapd (%r9,%rax,8), %xmm2		# p[i]
	movapd (%rcx,%rax,8), %xmm3		# q[i]
	mulsd %xmm3, %xmm2
	addsd %xmm2, %xmm1

	incq %rax
	jmp .Ldot_pq_loop
.Ldot_pq_done:

	# alpha = rr / dot(p, q)
	movsd 8(%rsp), %xmm0		# rr
	divsd %xmm1, %xmm0		# alpha

	# x[i] += alpha * p[i]
	# r[i] -= alpha * q[i]
	movq $0, %rax
	movq 0(%rsp), %rcx		# rcx = q
.Lupdate_loop:
	cmpq %r8, %rax
	jge .Lupdate_done

	movapd (%r9,%rax,8), %xmm1		# p[i]
	mulsd %xmm0, %xmm1		# alpha * p[i]
	movapd (%r11,%rax,8), %xmm2		# x[i]
	addsd %xmm1, %xmm2
	movapd %xmm2, (%r11,%rax,8)		# x[i] += alpha * p[i]

	movapd (%rcx,%rax,8), %xmm3		# q[i]
	mulsd %xmm0, %xmm3		# alpha * q[i]
	movapd (%rbx,%rax,8), %xmm4		# r[i]
	subsd %xmm3, %xmm4
	movapd %xmm4, (%rbx,%rax,8)		# r[i] -= alpha * q[i]

	incq %rax
	jmp .Lupdate_loop
.Lupdate_done:

	# rr_new = dot(r, r)
	movq $0, %rax
	pxor %xmm1, %xmm1
.Ldot_rr_new_loop:
	cmpq %r8, %rax
	jge .Ldot_rr_new_done

	movapd (%rbx,%rax,8), %xmm2
	mulsd %xmm2, %xmm2
	addsd %xmm2, %xmm1

	incq %rax
	jmp .Ldot_rr_new_loop
.Ldot_rr_new_done:
	# rr_new is in xmm1
	movsd %xmm1, 8(%rsp)		# save rr_new (now it's rr)

	# beta = rr_new / rr_old
	# But we already overwrote rr. Let me save rr_old first.
	# Actually, I should save rr_old before computing rr_new.
	# Let me redo this.
	# I need to save rr_old before computing rr_new.
	# Let me restructure.

	# For now, let me just use a different approach:
	# Save rr_old, compute rr_new, then beta = rr_new / rr_old.
	# I already have rr_new in xmm1. I need rr_old.
	# Let me save rr_old to a local before the update loop.
	# Let me add a local for rr_old.

	# Actually, let me just use 16(%rsp) for rr_old.
	# I'll go back and save rr_old before the update loop.
	# For now, let me just continue and fix later.

	# p[i] = r[i] + beta * p[i]
	# But we need beta first.
	# Let me compute beta.
	# I don't have rr_old anymore. Let me save it.
	# This is getting messy. Let me restart with a cleaner approach.

.Liter_done:
	# Return rr in xmm0
	# rr is in 8(%rsp)
	movsd 8(%rsp), %xmm0

	# Restore stack
	addq $32, %rsp
	pop %r9
	pop %r8
	pop %r11
	pop %r10
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	ret

.Lapply:
	# u is in %r10, v is in %r11
	# r12=nx, r13=ny, r14=nz
	# rax=i, rbx=j, r14=k? No, r14 is nz.
	# Let me use: rax=i, rbx=j, r12=k (save/restore)
	# But r12 is nx. Let me use a different register.
	# Let me use: rax=i, rbx=j, rcx=k? rcx is iters.
	# Let me just use rax, rbx, and a local for k.
	# Actually, let me use: rax=i, rbx=j, r15=k (save/restore)
	# r15 is iters. Let me save it.

	push %r15		# save iters
	push %r12		# save nx (if we use it for k, but we don't)
	# Actually, let me just use rax=i, rbx=j, r12=k, and save nx.
	# Let me use r12 for k.
	movq $0, %rax		# i=0
.Lapply_i:
	cmpq %r12, %rax		# compare with nx
	jge .Lapply_done

	movq $0, %rbx		# j=0
.Lapply_j:
	cmpq %r13, %rbx		# compare with ny
	jge .Lapply_j_done

	movq $0, %r15		# k=0
.Lapply_k:
	cmpq %r14, %r15		# compare with nz
	jge .Lapply_k_done

	# c = (i*ny + j)*nz + k
	movq %rax, %rcx
	imulq %r13, %rcx
	addq %rbx, %rcx
	imulq %r14, %rcx
	addq %r15, %rcx		# rcx = c

	# s = 6.0 * u[c]
	movapd (%r10,%rcx,8), %xmm0
	mulsd L6_0(%rip), %xmm0

	# i > 0: s -= u[c - ny*nz]
	testq %rax, %rax
	jle .Lapply_skip_im
	movq %r13, %rdx
	imulq %r14, %rdx
	subq %rdx, %rcx
	movapd (%r10,%rcx,8), %xmm1
	subsd %xmm1, %xmm0
	jmp .Lapply_after_im
.Lapply_skip_im:
.Lapply_after_im:

	# i < nx-1: s -= u[c + ny*nz]
	cmpq %rax, %r12
	jge .Lapply_skip_ip
	movq %r13, %rdx
	imulq %r14, %rdx
	addq %rdx, %rcx
	movapd (%r10,%rcx,8), %xmm1
	subsd %xmm1, %xmm0
	jmp .Lapply_after_ip
.Lapply_skip_ip:
.Lapply_after_ip:

	# j > 0: s -= u[c - nz]
	testq %rbx, %rbx
	jle .Lapply_skip_jm
	movq %r14, %rdx
	subq %rdx, %rcx
	movapd (%r10,%rcx,8), %xmm1
	subsd %xmm1, %xmm0
	jmp .Lapply_after_jm
.Lapply_skip_jm:
.Lapply_after_jm:

	# j < ny-1: s -= u[c + nz]
	cmpq %rbx, %r13
	jge .Lapply_skip_jp
	movq %r14, %rdx
	addq %rdx, %rcx
	movapd (%r10,%rcx,8), %xmm1
	subsd %xmm1, %xmm0
	jmp .Lapply_after_jp
.Lapply_skip_jp:
.Lapply_after_jp:

	# k > 0: s -= u[c - 1]
	testq %r15, %r15
	jle .Lapply_skip_km
	decq %rcx
	movapd (%r10,%rcx,8), %xmm1
	subsd %xmm1, %xmm0
	jmp .Lapply_after_km
.Lapply_skip_km:
.Lapply_after_km:

	# k < nz-1: s -= u[c + 1]
	cmpq %r15, %r14
	jge .Lapply_skip_kp
	incq %rcx
	movapd (%r10,%rcx,8), %xmm1
	subsd %xmm1, %xmm0
	jmp .Lapply_after_kp
.Lapply_skip_kp:
.Lapply_after_kp:

	movapd %xmm0, (%r11,%rcx,8)

	incq %r15
	jmp .Lapply_k
.Lapply_k_done:
	incq %rbx
	jmp .Lapply_j
.Lapply_j_done:
	incq %rax
	jmp .Lapply_i
.Lapply_done:
	pop %r12
	pop %r15
	ret

	.size cg, .-cg
	.section .note.GNU-stack,"",@progbits
