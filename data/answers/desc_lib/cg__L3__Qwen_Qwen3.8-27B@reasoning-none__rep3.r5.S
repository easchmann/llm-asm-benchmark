	.file	"cg.S"
	.globl	cg
	.type	cg, @function
	.text
	.p2align 4

/*
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * %rdi=nx, %rsi=ny, %rdx=nz, %rcx=iters, %r8=b, %r9=x, stack: work
 * Returns r.r in %xmm0
 */

cg:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r11
	pushq	%r10
	pushq	%r9
	pushq	%r8
	subq	$16, %rsp

	# Load arguments
	movq	%rdi, %r12		# r12 = nx
	movq	%rsi, %r13		# r13 = ny
	movq	%rdx, %r14		# r14 = nz
	movq	%rcx, %r15		# r15 = iters
	movq	%r8,  %rbx		# rbx = b
	movq	%r9,  %rbp		# rbp = x

	# work is at original rsp + 8
	# After 10 pushes (80 bytes) + 16 bytes sub = 96 bytes from original rsp
	# work = current_rsp + 96 + 8 = current_rsp + 104
	movq	104(%rsp), %r10	# r10 = work

	# Compute N = nx * ny * nz
	movq	%r12, %rax
	mulq	%r13		# rax = nx*ny
	mulq	%r14		# rax = N
	movq	%rax, %rcx		# rcx = N

	# Set up pointers for work array
	# r = work
	# p = work + N*8
	# Ap = work + 2*N*8
	movq	%r10, %r8		# r8 = r base
	movq	%rcx, %rax
	imulq	$8, %rax		# rax = N*8
	addq	%r10, %rax		# rax = p base
	movq	%rax, %r9		# r9 = p base
	movq	%rcx, %rax
	imulq	$16, %rax		# rax = 2*N*8
	addq	%r10, %rax		# rax = Ap base
	movq	%rax, %r11		# r11 = Ap base

	# Save N in memory for later
	movq	%rcx, 0(%rsp)	# save N at rsp

	# If iters == 0, compute r = b - A*x, return r.r
	cmpq	$0, %r15
	jne	L_cg_init

	# Compute Ax into Ap
	movq	%rbp, %rdi		# rdi = x
	movq	%r11, %rsi		# rsi = Ap
	call	apply_A

	# r = b - Ap
	movq	%rbx, %rdi		# b
	movq	%r11, %rsi		# Ap
	movq	%r8,  %rdx		# r
	movq	0(%rsp), %rcx	# N
	call	vec_sub

	# Compute r.r
	movq	%r8,  %rdi		# r
	movq	0(%rsp), %rcx	# N
	call	vec_dot		# returns in xmm0

	# Return r.r
	jmp	L_cg_return

L_cg_init:
	# Compute initial r = b - A*x
	# First compute Ax
	movq	%rbp, %rdi		# input = x
	movq	%r11, %rsi		# output = Ap
	call	apply_A

	# r = b - Ap
	movq	%rbx, %rdi		# b
	movq	%r11, %rsi		# Ap
	movq	%r8,  %rdx		# r
	movq	0(%rsp), %rcx	# N
	call	vec_sub

	# p = r
	movq	%r8,  %rdi		# r
	movq	%r9,  %rsi		# p
	movq	0(%rsp), %rcx	# N
	call	vec_copy

	# Compute r.r
	movq	%r8,  %rdi		# r
	movq	0(%rsp), %rcx	# N
	call	vec_dot		# returns in xmm0

	movsd	%xmm0, 8(%rsp)	# save old_r_dot

	# Check if converged (r.r == 0)
	movsd	8(%rsp), %xmm1
	pxor	%xmm2, %xmm2
	ucomisd	%xmm2, %xmm1
	jp	L_cg_return		# if unordered (NaN), just return
	je	L_cg_return		# if equal (zero), return

	# Main loop
	movq	%r15, %rax		# iterations remaining
L_cg_iter:
	cmpq	$0, %rax
	je	L_cg_final
	decq	%rax

	# Ap = A*p
	movq	%r9,  %rdi		# input = p
	movq	%r11, %rsi		# output = Ap
	call	apply_A

	# Compute p.Ap
	movq	%r9,  %rdi		# p
	movq	%r11, %rsi		# Ap
	movq	0(%rsp), %rcx	# N
	call	vec_dot		# xmm0 = p.Ap

	# alpha = old_r_dot / p.Ap
	movsd	8(%rsp), %xmm1	# xmm1 = old_r_dot
	divsd	%xmm0, %xmm1		# xmm1 = alpha

	# x += alpha * p
	movq	%rbp, %rdi		# x
	movq	%r9,  %rsi		# p
	movq	0(%rsp), %rcx	# N
	movsd	%xmm1, %xmm0	# alpha in xmm0
	call	vec_axpy

	# r -= alpha * Ap
	movq	%r8,  %rdi		# r
	movq	%r11, %rsi		# Ap
	movq	0(%rsp), %rcx	# N
	movsd	%xmm1, %xmm0	# alpha in xmm0
	call	vec_asub

	# new_rr = dot(r, r)
	movq	%r8,  %rdi		# r
	movq	0(%rsp), %rcx	# N
	call	vec_dot		# xmm0 = new_rr

	# Save new_rr before using it
	movsd	%xmm0, 16(%rsp)	# save new_rr

	# Check if new_rr is zero
	movsd	16(%rsp), %xmm1
	pxor	%xmm2, %xmm2
	ucomisd	%xmm2, %xmm1
	jp	L_cg_final
	je	L_cg_final

	# beta = new_rr / old_rr
	movsd	16(%rsp), %xmm1	# xmm1 = new_rr
	movsd	8(%rsp), %xmm2	# xmm2 = old_rr
	divsd	%xmm2, %xmm1	# xmm1 = beta

	# p = r + beta * p
	# This is: p[i] = r[i] + beta * p[i]
	movq	%r8,  %rdi		# r
	movq	%r9,  %rsi		# p
	movq	0(%rsp), %rcx	# N
	movsd	%xmm1, %xmm0	# beta in xmm0
	call	vec_xpby

	# old_rr = new_rr
	movsd	16(%rsp), %xmm0	# xmm0 = new_rr
	movsd	%xmm0, 8(%rsp)	# save as old_r_dot

	jmp	L_cg_iter

L_cg_final:
	# Return the last computed r.r
	# If we exited from the loop, new_rr was stored at 16(%rsp)
	# If we exited before the loop, old_r_dot is at 8(%rsp)
	# We need to determine which case we're in
	# Track whether we entered the loop at all
	# Simpler approach: just use 8(%rsp) for pre-loop exit, and for loop exit use 16(%rsp)
	# But we need to know which case. Let's use a flag or restructure.
	
	# Actually, let me just check: if we jumped from before the loop to L_cg_return,
	# we already returned. So if we reach L_cg_final, it must be from the loop.
	# The last computed r.r in the loop is at 16(%rsp)
	movsd	16(%rsp), %xmm0

L_cg_return:
	addq	$16, %rsp
	popq	%r8
	popq	%r9
	popq	%r10
	popq	%r11
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

# Helper: vec_sub(rdx[i] = rdi[i] - rsi[i]), rcx = N
vec_sub:
	pushq	%rbx
	pushq	%r12
L_vs_loop:
	cmpq	$0, %rcx
	je	L_vs_done
	movsd	(%rdi), %xmm1
	subsd	(%rsi), %xmm1
	movsd	%xmm1, (%rdx)
	addq	$8, %rdi
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rcx
	jmp	L_vs_loop
L_vs_done:
	popq	%r12
	popq	%rbx
	ret

# Helper: vec_copy(rsi[i] = rdi[i]), rcx = N
vec_copy:
	pushq	%rbx
	pushq	%r12
L_vc_loop:
	cmpq	$0, %rcx
	je	L_vc_done
	movsd	(%rdi), %xmm0
	movsd	%xmm0, (%rsi)
	addq	$8, %rdi
	addq	$8, %rsi
	decq	%rcx
	jmp	L_vc_loop
L_vc_done:
	popq	%r12
	popq	%rbx
	ret

# Helper: vec_dot(rdi, rsi, rcx=N) -> xmm0
vec_dot:
	pushq	%rbx
	pushq	%r12
	pxor	%xmm0, %xmm0
L_vd_loop:
	cmpq	$0, %rcx
	je	L_vd_done
	movsd	(%rdi), %xmm1
	mulsd	(%rsi), %xmm1
	addsd	%xmm1, %xmm0
	addq	$8, %rdi
	addq	$8, %rsi
	decq	%rcx
	jmp	L_vd_loop
L_vd_done:
	popq	%r12
	popq	%rbx
	ret

# Helper: vec_axpy(rdi[i] += alpha * rsi[i]), alpha in xmm0, rcx=N
vec_axpy:
	pushq	%rbx
	pushq	%r12
L_va_loop:
	cmpq	$0, %rcx
	je	L_va_done
	movsd	(%rsi), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	(%rdi), %xmm2
	addsd	%xmm1, %xmm2
	movsd	%xmm2, (%rdi)
	addq	$8, %rdi
	addq	$8, %rsi
	decq	%rcx
	jmp	L_va_loop
L_va_done:
	popq	%r12
	popq	%rbx
	ret

# Helper: vec_asub(rdi[i] -= alpha * rsi[i]), alpha in xmm0, rcx=N
vec_asub:
	pushq	%rbx
	pushq	%r12
L_as_loop:
	cmpq	$0, %rcx
	je	L_as_done
	movsd	(%rsi), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	(%rdi), %xmm2
	subsd	%xmm1, %xmm2
	movsd	%xmm2, (%rdi)
	addq	$8, %rdi
	addq	$8, %rsi
	decq	%rcx
	jmp	L_as_loop
L_as_done:
	popq	%r12
	popq	%rbx
	ret

# Helper: vec_xpby(rsi[i] = rdi[i] + alpha * rsi[i]), alpha in xmm0, rcx=N
vec_xpby:
	pushq	%rbx
	pushq	%r12
L_xp_loop:
	cmpq	$0, %rcx
	je	L_xp_done
	movsd	(%rsi), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	(%rdi), %xmm2
	addsd	%xmm2, %xmm1
	movsd	%xmm1, (%rsi)
	addq	$8, %rdi
	addq	$8, %rsi
	decq	%rcx
	jmp	L_xp_loop
L_xp_done:
	popq	%r12
	popq	%rbx
	ret

# Helper: apply_A: compute A*u, input in rdi, output in rsi
# nx in r12, ny in r13, nz in r14
apply_A:
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r11
	pushq	%r10
	pushq	%rbx
	pushq	%r8

	movq	%rdi, %r15		# r15 = input u
	movq	%rsi, %rbx		# rbx = output Ap

	movq	$0, %r10		# r10 = i
L_aa_i:
	cmpq	%r12, %r10
	jge	L_aa_done
	movq	$0, %r11		# r11 = j
L_aa_j:
	cmpq	%r13, %r11
	jge	L_aa_next_i
	movq	$0, %rax		# rax = k
L_aa_k:
	cmpq	%r14, %rax
	jge	L_aa_next_j

	# index = (i*ny + j)*nz + k
	movq	%r10, %rdx
	imulq	%r13, %rdx		# rdx = i*ny
	addq	%r11, %rdx		# rdx = i*ny+j
	imulq	%r14, %rdx		# rdx = (i*ny+j)*nz
	addq	%rax, %rdx		# rdx = index

	movq	%rdx, %rcx
	imulq	$8, %rcx		# rcx = index*8

	# Load center
	movsd	(%r15, %rcx), %xmm0

	# 6*center
	movsd	L_six(%rip), %xmm1
	mulsd	%xmm1, %xmm0

	# Subtract neighbors
	# i-1
	cmpq	$0, %r10
	jle	L_aa_no_im1
	movq	%r10, %r8
	decq	%r8
	movq	%r8, %rdx
	imulq	%r13, %rdx
	addq	%r11, %rdx
	imulq	%r14, %rdx
	addq	%rax, %rdx
	movq	%rdx, %rcx
	imulq	$8, %rcx
	subsd	(%r15, %rcx), %xmm0
L_aa_no_im1:

	# i+1
	cmpq	%r12, %r10
	jge	L_aa_no_ip1
	movq	%r10, %r8
	incq	%r8
	movq	%r8, %rdx
	imulq	%r13, %rdx
	addq	%r11, %rdx
	imulq	%r14, %rdx
	addq	%rax, %rdx
	movq	%rdx, %rcx
	imulq	$8, %rcx
	subsd	(%r15, %rcx), %xmm0
L_aa_no_ip1:

	# j-1
	cmpq	$0, %r11
	jle	L_aa_no_jm1
	movq	%r11, %r8
	decq	%r8
	movq	%r10, %rdx
	imulq	%r13, %rdx
	addq	%r8, %rdx
	imulq	%r14, %rdx
	addq	%rax, %rdx
	movq	%rdx, %rcx
	imulq	$8, %rcx
	subsd	(%r15, %rcx), %xmm0
L_aa_no_jm1:

	# j+1
	cmpq	%r13, %r11
	jge	L_aa_no_jp1
	movq	%r11, %r8
	incq	%r8
	movq	%r10, %rdx
	imulq	%r13, %rdx
	addq	%r8, %rdx
	imulq	%r14, %rdx
	addq	%rax, %rdx
	movq	%rdx, %rcx
	imulq	$8, %rcx
	subsd	(%r15, %rcx), %xmm0
L_aa_no_jp1:

	# k-1
	cmpq	$0, %rax
	jle	L_aa_no_km1
	movq	%rax, %r8
	decq	%r8
	movq	%r10, %rdx
	imulq	%r13, %rdx
	addq	%r11, %rdx
	imulq	%r14, %rdx
	addq	%r8, %rdx
	movq	%rdx, %rcx
	imulq	$8, %rcx
	subsd	(%r15, %rcx), %xmm0
L_aa_no_km1:

	# k+1
	cmpq	%r14, %rax
	jge	L_aa_no_kp1
	movq	%rax, %r8
	incq	%r8
	movq	%r10, %rdx
	imulq	%r13, %rdx
	addq	%r11, %rdx
	imulq	%r14, %rdx
	addq	%r8, %rdx
	movq	%rdx, %rcx
	imulq	$8, %rcx
	subsd	(%r15, %rcx), %xmm0
L_aa_no_kp1:

	# Store result
	movsd	%xmm0, (%rbx, %rcx)

	addq	$1, %rax
	jmp	L_aa_k
L_aa_next_j:
	addq	$1, %r11
	jmp	L_aa_j
L_aa_next_i:
	addq	$1, %r10
	jmp	L_aa_i
L_aa_done:
	popq	%r8
	popq	%rbx
	popq	%r10
	popq	%r11
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	ret

	.data
	.p2align 3
L_six:
	.long	0x40180000
	.long	0x00000000

	.section .note.GNU-stack, "", @progbits
	.size cg, 0
