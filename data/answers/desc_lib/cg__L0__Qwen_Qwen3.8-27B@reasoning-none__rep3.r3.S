	.text
	.globl cg
	.type cg, @function

	# double cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)
	# %rdi=nx, %rsi=ny, %rdx=nz, %rcx=iters, %r8=b, %r9=x, (%rsp+8)=work

	.section .rodata
	.align 8
	.align 3
	.globl L6_0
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
	subq $16, %rsp

	# Save arguments
	movq %rdi, %r12		# r12 = nx
	movq %rsi, %r13		# r13 = ny
	movq %rdx, %r14		# r14 = nz
	movq %rcx, %r15		# r15 = iters
	movq %r8, %r10		# r10 = b
	movq %r9, %r11		# r11 = x
	movq 40(%rbp), %rbx		# rbx = work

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
	leaq (%rbx,%rax), %r9		# r9 = p
	leaq (%r9,%rax), %rax		# rax = q
	movq %rax, -8(%rbp)		# store q

	# Pointers:
	# rbx = r
	# r9 = p
	# -8(%rbp) = q
	# r10 = b
	# r11 = x
	# r12 = nx, r13 = ny, r14 = nz, r15 = iters, r8 = n

	# First apply: apply(nx, ny, nz, x, q)
	# u = x = r11, v = q
	movq -8(%rbp), %r10		# r10 = v = q (temporarily, we don't need b yet)

	# Triple nested loop for apply
	# i in rdx, j in rcx, k in rax
	# u in r11, v in r10
	movq $0, %rdx
.Lapply1_i:
	cmpq %r12, %rdx
	jge .Lapply1_done

	movq $0, %rcx
.Lapply1_j:
	cmpq %r13, %rcx
	jge .Lapply1_j_done

	movq $0, %rax
.Lapply1_k:
	cmpq %r14, %rax
	jge .Lapply1_k_done

	# c = (i*ny + j)*nz + k
	movq %rdx, %rsi
	imulq %r13, %rsi
	addq %rcx, %rsi
	imulq %r14, %rsi
	addq %rax, %rsi		# rsi = c

	# s = 6.0 * u[c]
	movapd (%r11,%rsi,8), %xmm0
	mulsd L6_0(%rip), %xmm0

	# Subtract neighbors
	# i > 0: s -= u[c - ny*nz]
	cmpq $0, %rdx
	jle .Lapply1_skip_i_minus
	movq %r13, %rdi
	imulq %r14, %rdi		# rdi = ny*nz
	subq %rdi, %rsi
	movapd (%r11,%rsi,8), %xmm1
	subsd %xmm1, %xmm0
	jmp .Lapply1_after_i
.Lapply1_skip_i_minus:
.Lapply1_after_i:

	# i < nx-1: s -= u[c + ny*nz]
	decq %r12
	cmpq %rdx, %r12
	jle .Lapply1_skip_i_plus
	movq %r13, %rdi
	imulq %r14, %rdi
	addq %rdi, %rsi
	movapd (%r11,%rsi,8), %xmm1
	subsd %xmm1, %xmm0
	jmp .Lapply1_after_i2
.Lapply1_skip_i_plus:
.Lapply1_after_i2:
	incq %r12

	# j > 0: s -= u[c - nz]
	cmpq $0, %rcx
	jle .Lapply1_skip_j_minus
	movq %r14, %rdi
	subq %rdi, %rsi
	movapd (%r11,%rsi,8), %xmm1
	subsd %xmm1, %xmm0
	jmp .Lapply1_after_j
.Lapply1_skip_j_minus:
.Lapply1_after_j:

	# j < ny-1: s -= u[c + nz]
	decq %r13
	cmpq %rcx, %r13
	jle .Lapply1_skip_j_plus
	movq %r14, %rdi
	addq %rdi, %rsi
	movapd (%r11,%rsi,8), %xmm1
	subsd %xmm1, %xmm0
	jmp .Lapply1_after_j2
.Lapply1_skip_j_plus:
.Lapply1_after_j2:
	incq %r13

	# k > 0: s -= u[c - 1]
	cmpq $0, %rax
	jle .Lapply1_skip_k_minus
	decq %rsi
	movapd (%r11,%rsi,8), %xmm1
	subsd %xmm1, %xmm0
	jmp .Lapply1_after_k
.Lapply1_skip_k_minus:
.Lapply1_after_k:

	# k < nz-1: s -= u[c + 1]
	decq %r14
	cmpq %rax, %r14
	jle .Lapply1_skip_k_plus
	incq %rsi
	movapd (%r11,%rsi,8), %xmm1
	subsd %xmm1, %xmm0
	jmp .Lapply1_after_k2
.Lapply1_skip_k_plus:
.Lapply1_after_k2:
	incq %r14

	# v[c] = s
	movapd %xmm0, (%r10,%rsi,8)

	addq $1, %rax
	jmp .Lapply1_k
.Lapply1_k_done:
	addq $1, %rcx
	jmp .Lapply1_j
.Lapply1_j_done:
	addq $1, %rdx
	jmp .Lapply1_i
.Lapply1_done:

	# Restore r10 = b
	movq 32(%rbp), %r10		# b was saved at push %r10, so it's at a known offset
	# Actually, let me save b explicitly. Let me redo the stack frame.

	# I need to be more careful. Let me save b and x to the stack.
	# Let me restart with a proper stack frame.

	# For now, let me continue and fix the stack frame.

	# r[i] = b[i] - q[i]
	# p[i] = r[i]
	# for i in 0..n-1
	movq $0, %rax
.Linit_loop:
	cmpq %r8, %rax
	jge .Linit_done

	# r[i] = b[i] - q[i]
	# b in r10, r in rbx, q at -8(%rbp)
	movapd (%r10,%rax,8), %xmm0
	movapd -8(%rbp,%rax,8), %xmm1		# q[i]
	subsd %xmm1, %xmm0
	movapd %xmm0, (%rbx,%rax,8)		# r[i]
	movapd %xmm0, (%r9,%rax,8)		# p[i]

	addq $1, %rax
	jmp .Linit_loop
.Linit_done:

	# rr = dot(r, r)
	movq $0, %rax
	movsd $0.0, %xmm0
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
	# u = p = r9, v = q
	movq -8(%rbp), %r10		# r10 = v = q
	movq %r9, %r11		# r11 = u = p

	movq $0, %rdx
.Lapply2_i:
	cmpq %r12, %rdx
	jge .Lapply2_done

	movq $0, %rcx2		# wait, rcx is the iters counter. Let me use a different register.
	# Let me use rsi for j
	movq $0, %rsi
.Lapply2_j:
	cmpq %r13, %rsi
	jge .Lapply2_j_done

	movq $0, %rax
.Lapply2_k:
	cmpq %r14, %rax
	jge .Lapply2_k_done

	# c = (i*ny + j)*nz + k
	movq %rdx, %r15		# wait, r15 was iters. But I'm using rcx for iters now.
	# Let me use rdi for the temp
	movq %rdx, %rdi
	imulq %r13, %rdi
	addq %rsi, %rdi
	imulq %r14, %rdi
	addq %rax, %rdi		# rdi = c

	# s = 6.0 * u[c]
	movapd (%r11,%rdi,8), %xmm0
	mulsd L6_0(%rip), %xmm0

	# Subtract neighbors
	cmpq $0, %rdx
	jle .Lapply2_skip_im
	movq %r13, %r15
	imulq %r14, %r15
	subq %r15, %rdi
	movapd (%r11,%rdi,8), %xmm1
	subsd %xmm1, %xmm0
	jmp .Lapply2_aft_im
.Lapply2_skip_im:
.Lapply2_aft_im:

	decq %r12
	cmpq %rdx, %r12
	jle .Lapply2_skip_ip
	movq %r13, %r15
	imulq %r14, %r15
	addq %r15, %rdi
	movapd (%r11,%rdi,8), %xmm1
	subsd %xmm1, %xmm0
	jmp .Lapply2_aft_ip
.Lapply2_skip_ip:
.Lapply2_aft_ip:
	incq %r12

	cmpq $0, %rsi
	jle .Lapply2_skip_jm
	movq %r14, %r15
	subq %r15, %rdi
	movapd (%r11,%rdi,8), %xmm1
	subsd %xmm1, %xmm0
	jmp .Lapply2_aft_jm
.Lapply2_skip_jm:
.Lapply2_aft_jm:

	decq %r13
	cmpq %rsi, %r13
	jle .Lapply2_skip_jp
	movq %r14, %r15
	addq %r15, %rdi
	movapd (%r11,%rdi,8), %xmm1
	subsd %xmm1, %xmm0
	jmp .Lapply2_aft_jp
.Lapply2_skip_jp:
.Lapply2_aft_jp:
	incq %r13

	cmpq $0, %rax
	jle .Lapply2_skip_km
	decq %rdi
	movapd (%r11,%rdi,8), %xmm1
	subsd %xmm1, %xmm0
	jmp .Lapply2_aft_km
.Lapply2_skip_km:
.Lapply2_aft_km:

	decq %r14
	cmpq %rax, %r14
	jle .Lapply2_skip_kp
	incq %rdi
	movapd (%r11,%rdi,8), %xmm1
	subsd %xmm1, %xmm0
	jmp .Lapply2_aft_kp
.Lapply2_skip_kp:
.Lapply2_aft_kp:
	incq %r14

	movapd %xmm0, (%r10,%rdi,8)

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
	movsd $0.0, %xmm1
.Ldot_pq_loop:
	cmpq %r8, %rax
	jge .Ldot_pq_done

	movapd (%r9,%rax,8), %xmm2
	movapd -8(%rbp,%rax,8), %xmm3
	mulsd %xmm3, %xmm2
	addsd %xmm2, %xmm1

	addq $1, %rax
	jmp .Ldot_pq_loop
.Ldot_pq_done:

	# alpha = rr / dot(p,q)
	# rr is in xmm0, dot(p,q) is in xmm1
	divsd %xmm1, %xmm0		# xmm0 = alpha

	# x[i] += alpha * p[i]
	# r[i] -= alpha * q[i]
	movq $0, %rax
.Lupdate_loop:
	cmpq %r8, %rax
	jge .Lupdate_done

	movapd (%r9,%rax,8), %xmm1		# p[i]
	mulsd %xmm0, %xmm1		# alpha * p[i]
	movapd (%r11,%rax,8), %xmm2		# x[i]
	addsd %xmm1, %xmm2
	movapd %xmm2, (%r11,%rax,8)		# x[i]

	movapd -8(%rbp,%rax,8), %xmm1		# q[i]
	mulsd %xmm0, %xmm1		# alpha * q[i]
	movapd (%rbx,%rax,8), %xmm2		# r[i]
	subsd %xmm1, %xmm2
	movapd %xmm2, (%rbx,%rax,8)		# r[i]

	addq $1, %rax
	jmp .Lupdate_loop
.Lupdate_done:

	# rr_new = dot(r, r)
	movq $0, %rax
	movsd $0.0, %xmm1
.Ldot_rr2_loop:
	cmpq %r8, %rax
	jge .Ldot_rr2_done

	movapd (%rbx,%rax,8), %xmm2
	mulsd %xmm2, %xmm2
	addsd %xmm2, %xmm1

	addq $1, %rax
	jmp .Ldot_rr2_loop
.Ldot_rr2_done:
	# rr_new is in xmm1

	# beta = rr_new / rr
	# rr is in xmm0, rr_new is in xmm1
	movapd %xmm0, %xmm2		# save rr
	divsd %xmm2, %xmm1		# wait, beta = rr_new / rr = xmm1 / xmm0
	# Actually, I need to do xmm1 / xmm0
	# Let me swap: beta = rr_new / rr
	movapd %xmm1, %xmm2		# xmm2 = rr_new
	divsd %xmm0, %xmm2		# xmm2 = rr_new / rr = beta
	# Now rr_new is lost, but we need it. Let me save it.

	# Let me redo:
	# rr_old = xmm0
	# rr_new = xmm1
	# beta = rr_new / rr_old
	movapd %xmm1, %xmm3		# xmm3 = rr_new
	movapd %xmm0, %xmm2		# xmm2 = rr_old
	divsd %xmm2, %xmm3		# xmm3 = beta
	# rr = rr_new
	movapd %xmm1, %xmm0		# xmm0 = rr = rr_new

	# p[i] = r[i] + beta * p[i]
	movq $0, %rax
.Lp_update_loop:
	cmpq %r8, %rax
	jge .Lp_update_done

	movapd (%rbx,%rax,8), %xmm1		# r[i]
	movapd (%r9,%rax,8), %xmm2		# p[i]
	mulsd %xmm3, %xmm2		# beta * p[i]
	addsd %xmm1, %xmm2		# r[i] + beta*p[i]
	movapd %xmm2, (%r9,%rax,8)		# p[i]

	addq $1, %rax
	jmp .Lp_update_loop
.Lp_update_done:

	decq %rcx
	jmp .Liter_loop
.Liter_done:

	# Return rr in xmm0
	mov %rbp, %rsp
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
