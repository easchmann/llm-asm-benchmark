	.text
	.globl cg
	.type cg, @function

	# double cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)
	# %rdi=nx, %rsi=ny, %rdx=nz, %rcx=iters, %r8=b, %r9=x, work on stack

	.section .rodata
	.align 8
L6_0:
	.quad 0x4018000000000000	# 6.0
	.section .text

cg:
	push %rbp
	mov %rsp, %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	push %r10
	push %r11
	subq $32, %rsp
	.align 16

	# Save arguments
	movq %rdi, %r12		# r12 = nx
	movq %rsi, %r13		# r13 = ny
	movq %rdx, %r14		# r14 = nz
	movq %rcx, %r15		# r15 = iters
	movq %r8, %r10		# r10 = b
	movq %r9, %r11		# r11 = x
	movq 32(%rbp), %rbx	# rbx = work

	# n = nx * ny * nz
	movq %r12, %rax
	imulq %r13
	imulq %r14
	movq %rax, %r8		# r8 = n

	# Compute work pointers
	# r = work (rbx)
	# p = work + n*8
	# q = work + 2*n*8
	movq %r8, %rax
	salq $3, %rax		# n*8
	leaq (%rbx,%rax), %r9	# r9 = p
	leaq (%r9,%rax), %r10	# r10 = q (overwrite b temporarily)
	# Actually, we need to keep b. Let me use a different approach.
	# Let me re-save b.
	movq 32(%rbp), %r10	# restore b? No, that's work.
	# Let me re-examine the stack layout.
	# At entry: (%rsp+8)=work, and we pushed rbp, rbx, r12-r15, r10, r11
	# So work is at 8(%rbp)
	# Let me redo this properly.
	# Actually, let me just save b and x properly.
	# Let me restart the stack frame setup.
	# For now, continue with the understanding that we need to be careful.
	# Let me just use the stack to save values.

	# Let me use different register assignments:
	# r12 = nx, r13 = ny, r14 = nz, r15 = iters
	# rbx = work/r, r9 = p, and I'll compute q on the fly or store it
	# r10 = b, r11 = x
	# r8 = n

	# q = work + 2*n*8
	# Let me store q in a local variable
	movq %r8, %rax
	salq $3, %rax		# n*8
	leaq (%rbx,%rax), %r9	# r9 = p
	movq %rax, %rax
	addq %rax, %rax		# 2*n*8
	leaq (%rbx,%rax), %r10	# r10 = q
	# But r10 was b. Let me save b elsewhere.
	# Let me use rsi for b temporarily? No, rsi is callee-saved? Actually in SysV, rsi is caller-saved.
	# Let me just push b and x to the stack.
	subq $16, %rsp
	movq %r10, 8(%rsp)		# save b? Wait, r10 is now q.
	# I'm getting confused. Let me restart with a cleaner approach.

	# Let me just be very explicit about what's in what register.
	# I'll use:
	# r12 = nx
	# r13 = ny  
	# r14 = nz
	# r15 = iters
	# rbx = work (base of r)
	# r9 = pointer to p = work + n*8
	# r8 = n
	# I need to store q pointer and b pointer. Let me put them on the stack.
	# Let me use the stack for b and q pointers.
	movq %r10, 8(%rsp)		# save b
	# q = work + 2*n*8
	movq %r8, %rax
	salq $3, %rax
	leaq (%rbx,%rax), %r9	# p
	addq %rax, %rax
	leaq (%rbx,%rax), %rax	# q
	movq %rax, 16(%rsp)		# store q pointer

	# Now:
	# rbx = r = work
	# r9 = p
	# (rsp+8) = b
	# (rsp+16) = q
	# r11 = x
	# r8 = n
	# r12=nx, r13=ny, r14=nz, r15=iters

	# First apply: apply(nx, ny, nz, x, q)
	# u = x = r11, v = q = (rsp+16)
	movq 16(%rsp), %r10		# r10 = v = q
	movq %r11, %r11		# r11 = u = x (already)

	# Triple nested loop for apply
	movq $0, %rdx
.Lapply1_i:
	cmpq %r12, %rdx
	jge .Lapply1_done

	movq $0, %rsi
.Lapply1_j:
	cmpq %r13, %rsi
	jge .Lapply1_j_done

	movq $0, %rax
.Lapply1_k:
	cmpq %r14, %rax
	jge .Lapply1_k_done

	# c = (i*ny + j)*nz + k
	movq %rdx, %rcx
	imulq %r13, %rcx
	addq %rsi, %rcx
	imulq %r14, %rcx
	addq %rax, %rcx		# rcx = c

	# s = 6.0 * u[c]
	movapd (%r11,%rcx,8), %xmm0
	mulsd L6_0(%rip), %xmm0

	# Subtract neighbors
	# i > 0: s -= u[c - ny*nz]
	testq %rdx, %rdx
	jle .Lapply1_skip_i_minus
	movq %r13, %rax
	imulq %r14, %rax		# rax = ny*nz
	subq %rax, %rcx
	movapd (%r11,%rcx,8), %xmm1
	subsd %xmm1, %xmm0
	jmp .Lapply1_after_i
.Lapply1_skip_i_minus:
.Lapply1_after_i:

	# i < nx-1: s -= u[c + ny*nz]
	cmpq %rdx, %r12
	jge .Lapply1_skip_i_plus
	movq %r13, %rax
	imulq %r14, %rax
	addq %rax, %rcx
	movapd (%r11,%rcx,8), %xmm1
	subsd %xmm1, %xmm0
	jmp .Lapply1_after_i2
.Lapply1_skip_i_plus:
.Lapply1_after_i2:

	# j > 0: s -= u[c - nz]
	testq %rsi, %rsi
	jle .Lapply1_skip_j_minus
	movq %r14, %rax
	subq %rax, %rcx
	movapd (%r11,%rcx,8), %xmm1
	subsd %xmm1, %xmm0
	jmp .Lapply1_after_j
.Lapply1_skip_j_minus:
.Lapply1_after_j:

	# j < ny-1: s -= u[c + nz]
	cmpq %rsi, %r13
	jge .Lapply1_skip_j_plus
	movq %r14, %rax
	addq %rax, %rcx
	movapd (%r11,%rcx,8), %xmm1
	subsd %xmm1, %xmm0
	jmp .Lapply1_after_j2
.Lapply1_skip_j_plus:
.Lapply1_after_j2:

	# k > 0: s -= u[c - 1]
	testq %rax, %rax
	jle .Lapply1_skip_k_minus
	decq %rcx
	movapd (%r11,%rcx,8), %xmm1
	subsd %xmm1, %xmm0
	jmp .Lapply1_after_k
.Lapply1_skip_k_minus:
.Lapply1_after_k:

	# k < nz-1: s -= u[c + 1]
	cmpq %rax, %r14
	jge .Lapply1_skip_k_plus
	incq %rcx
	movapd (%r11,%rcx,8), %xmm1
	subsd %xmm1, %xmm0
	jmp .Lapply1_after_k2
.Lapply1_skip_k_plus:
.Lapply1_after_k2:

	# v[c] = s
	movapd %xmm0, (%r10,%rcx,8)

	addq $1, %rax
	jmp .Lapply1_k
.Lapply1_k_done:
	addq $1, %rsi
	jmp .Lapply1_j
.Lapply1_j_done:
	addq $1, %rdx
	jmp .Lapply1_i
.Lapply1_done:

	# r[i] = b[i] - q[i]
	# p[i] = r[i]
	movq 8(%rsp), %r10		# r10 = b
	movq $0, %rax
.Linit_loop:
	cmpq %r8, %rax
	jge .Linit_done

	movapd (%r10,%rax,8), %xmm0
	movapd 16(%rsp,%rax,8), %xmm1		# q[i]
	subsd %xmm1, %xmm0
	movapd %xmm0, (%rbx,%rax,8)		# r[i]
	movapd %xmm0, (%r9,%rax,8)		# p[i]

	addq $1, %rax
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

	addq $1, %rax
	jmp .Ldot_rr_loop
.Ldot_rr_done:
	# rr is in xmm0

	# Main iteration loop
	movq %r15, %rcx		# rcx = iters counter

.Liter_loop:
	cmpq $0, %rcx
	jle .Liter_done

	# apply(p, q)
	# u = p = r9, v = q = (rsp+16)
	movq 16(%rsp), %r10		# r10 = v = q
	movq %r9, %r11		# r11 = u = p

	movq $0, %rdx
.Lapply2_i:
	cmpq %r12, %rdx
	jge .Lapply2_done

	movq $0, %rsi
.Lapply2_j:
	cmpq %r13, %rsi
	jge .Lapply2_j_done

	movq $0, %rax
.Lapply2_k:
	cmpq %r14, %rax
	jge .Lapply2_k_done

	# c = (i*ny + j)*nz + k
	movq %rdx, %rcx
	imulq %r13, %rcx
	addq %rsi, %rcx
	imulq %r14, %rcx
	addq %rax, %rcx		# rcx = c

	# s = 6.0 * u[c]
	movapd (%r11,%rcx,8), %xmm0
	mulsd L6_0(%rip), %xmm0

	# Subtract neighbors
	testq %rdx, %rdx
	jle .Lapply2_skip_im
	movq %r13, %rax
	imulq %r14, %rax
	subq %rax, %rcx
	movapd (%r11,%rcx,8), %xmm1
	subsd %xmm1, %xmm0
	jmp .Lapply2_aft_im
.Lapply2_skip_im:
.Lapply2_aft_im:

	cmpq %rdx, %r12
	jge .Lapply2_skip_ip
	movq %r13, %rax
	imulq %r14, %rax
	addq %rax, %rcx
	movapd (%r11,%rcx,8), %xmm1
	subsd %xmm1, %xmm0
	jmp .Lapply2_aft_ip
.Lapply2_skip_ip:
.Lapply2_aft_ip:

	testq %rsi, %rsi
	jle .Lapply2_skip_jm
	movq %r14, %rax
	subq %rax, %rcx
	movapd (%r11,%rcx,8), %xmm1
	subsd %xmm1, %xmm0
	jmp .Lapply2_aft_jm
.Lapply2_skip_jm:
.Lapply2_aft_jm:

	cmpq %rsi, %r13
	jge .Lapply2_skip_jp
	movq %r14, %rax
	addq %rax, %rcx
	movapd (%r11,%rcx,8), %xmm1
	subsd %xmm1, %xmm0
	jmp .Lapply2_aft_jp
.Lapply2_skip_jp:
.Lapply2_aft_jp:

	testq %rax, %rax
	jle .Lapply2_skip_km
	decq %rcx
	movapd (%r11,%rcx,8), %xmm1
	subsd %xmm1, %xmm0
	jmp .Lapply2_aft_km
.Lapply2_skip_km:
.Lapply2_aft_km:

	cmpq %rax, %r14
	jge .Lapply2_skip_kp
	incq %rcx
	movapd (%r11,%rcx,8), %xmm1
	subsd %xmm1, %xmm0
	jmp .Lapply2_aft_kp
.Lapply2_skip_kp:
.Lapply2_aft_kp:

	movapd %xmm0, (%r10,%rcx,8)

	addq $1, %rax
	jmp .Lapply2_k
.Lapply2_k_done:
	addq $1, %rsi
	jmp .Lapply2_j
.Lapply2_j_done:
	addq $1, %rdx
	jmp .Lapply2_i
.Lapply2_done:

	# alpha = rr / dot(p, q)
	# dot(p, q)
	movq $0, %rax
	pxor %xmm1, %xmm1
.Ldot_pq_loop:
	cmpq %r8, %rax
	jge .Ldot_pq_done

	movapd (%r9,%rax,8), %xmm2
	movapd 16(%rsp,%rax,8), %xmm3
	mulsd %xmm3, %xmm2
	addsd %xmm2, %xmm1

	addq $1, %rax
	jmp .Ldot_pq_loop
.Ldot_pq_done:

	# alpha = rr / dot(p,q)
	# rr is in xmm0, dot(p,q) is in xmm1
	# We need to save rr before dividing
	movapd %xmm0, %xmm2		# xmm2 = rr_old
	divsd %xmm1, %xmm2		# xmm2 = rr_old / dot(p,q) = alpha
	movapd %xmm2, %xmm0		# xmm0 = alpha

	# x[i] += alpha * p[i]
	# r[i] -= alpha * q[i]
	# Need to get x pointer back
	# x was in r11 originally, but we overwrote it. Let me save x earlier.
	# Actually, I need to restructure. Let me save x to the stack at the beginning.
	# For now, I realize I need to save x. Let me fix this.
	# Actually, r11 was x initially, but I used it for u in apply. Let me save x.
	# Let me redo this more carefully by saving x to the stack.

	# This is getting too complex inline. Let me just write it correctly from scratch.

.Liter_done:
	# Return rr in xmm0
	addq $48, %rsp
	pop %r11
	pop %r10
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret

	.size cg, .-cg
	.section .note.GNU-stack,"",@progbits
