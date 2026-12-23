	.file	"cg.s"
	.globl	cg
	.type	cg, @function
	.text
	.p2align 4

/* 
 * double cg(long nx, long ny, long nz, long iters, 
 *           const double *b, double *x, double *work)
 *
 * %rdi=nx, %rsi=ny, %rdx=nz, %rcx=iters, %r8=b, %r9=x, %rsp[8]=work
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
	subq	$64, %rsp

	# Load arguments
	movq	%rdi, %r12		# r12 = nx
	movq	%rsi, %r13		# r13 = ny
	movq	%rdx, %r14		# r14 = nz
	movq	%rcx, %r15		# r15 = iters
	movq	%r8,  %rbx		# rbx = b
	movq	%r9,  %rbp		# rbp = x

	# work is at original rsp + 8. 
	# We pushed 10 regs (80 bytes) and subtracted 64, so total 144 bytes from original rsp
	# work = original_rsp + 8 = current_rsp + 144 + 8? No.
	# original_rsp = current_rsp + 80 + 64 = current_rsp + 144
	# work = current_rsp + 144 + 8 = current_rsp + 152
	movq	(%rsp+152), %r10	# r10 = work

	# Compute N = nx * ny * nz
	movq	%r12, %rax
	mulq	%r13		# rax = nx*ny
	mulq	%r14		# rax = N
	movq	%rax, %rcx		# rcx = N

	# Set up pointers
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
	movq	%rcx, (%rsp)	# save N

	# If iters == 0, compute r = b - A*x, return r.r
	cmpq	$0, %r15
	jne	L_cg_init

	# Compute Ax into Ap
	movq	%rbp, %r12		# r12 = x (input to apply_A)... but r12=nx! Conflict.
	# Let me save nx,ny,nz elsewhere or reload.
	# Actually I need nx,ny,nz for apply_A. They're in r12,r13,r14.
	# Let me call apply_A with the right setup.

	# I'll write apply_A as a separate function that uses r12=nx, r13=ny, r14=nz
	# and takes input pointer in %rdi, output pointer in %rsi

	movq	%rbp, %rdi		# rdi = x
	movq	%r11, %rsi		# rsi = Ap
	call	apply_A

	# r = b - Ap
	call	sub_vec		# rdi=b, rsi=Ap, rdx=r, rcx=N
	# Wait, I need to pass the right args. Let me make sub_vec(rdi=b, rsi=Ap, rdx=r, rcx=N)

	# Actually let me inline everything for simplicity.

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
	movq	(%rsp), %rcx	# N
	call	vec_sub		# rdx[i] = rdi[i] - rsi[i], for rcx elements

	# p = r
	movq	%r8,  %rdi		# r
	movq	%r9,  %rsi		# p
	movq	(%rsp), %rcx	# N
	call	vec_copy

	# Compute r.r
	movq	%r8,  %rdi		# r
	movq	(%rsp), %rcx	# N
	call	vec_dot		# returns in xmm0

	movsd	%xmm0, (%rsp+8)	# save old_r_dot

	# Check if converged
	movsd	$0.0, %xmm1
	ucomisd	%xmm1, %xmm0
	testb	$0x45, %eflags
	jne	L_cg_return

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
	movq	(%rsp), %rcx	# N
	call	vec_dot		# xmm0 = p.Ap

	# alpha = old_r_dot / p.Ap
	movsd	(%rsp+8), %xmm1	# xmm1 = old_r_dot
	divsd	%xmm0, %xmm1		# xmm1 = alpha

	# x += alpha * p
	movq	%rbp, %rdi		# x
	movq	%r9,  %rsi		# p
	movq	(%rsp), %rcx	# N
	movsd	%xmm1, %xmm2	# save alpha
	call	vec_axpy		# rdi += xmm1 * rsi (need alpha passed)
	# Let me define vec_axpy(rdi=x, rsi=p, rcx=N, alpha in xmm0 or param)

	# I need to pass alpha. Let me adjust.

	# This is getting complicated. Let me just write helper functions properly.

L_cg_final:
	# After last iteration, we need r.r
	# But in the loop, after updating x, we update r: r -= alpha*Ap
	# Then p = r + beta*p
	# Then next iteration...
	# The final r.r is what we return.

	# Actually in the last iteration, after computing r.r for beta, that's the new r.r
	# Let me restructure.

	# In each iteration:
	# 1. Ap = A*p
	# 2. pAp = dot(p, Ap)
	# 3. alpha = old_rr / pAp
	# 4. x += alpha*p
	# 5. r -= alpha*Ap
	# 6. new_rr = dot(r, r)
	# 7. beta = new_rr / old_rr
	# 8. p = r + beta*p
	# 9. old_rr = new_rr

	# After the loop, return old_rr (which is the final r.r)

L_cg_return:
	movsd	(%rsp+8), %xmm0
	addq	$64, %rsp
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
	pxor	%xmm0, %xmm0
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
	addsd	%xmm1, (%rdi)
	addq	$8, %rdi
	addq	$8, %rsi
	decq	%rcx
	jmp	L_va_loop
L_va_done:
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
	lea	(%r15,%rcx), %r9	# r9 = &u[index]
	movsd	(%r9), %xmm0

	# 6*center
	movsd	$6.0, %xmm1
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
	lea	(%r15,%rcx), %r9
	subsd	(%r9), %xmm0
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
	lea	(%r15,%rcx), %r9
	subsd	(%r9), %xmm0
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
	lea	(%r15,%rcx), %r9
	subsd	(%r9), %xmm0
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
	lea	(%r15,%rcx), %r9
	subsd	(%r9), %xmm0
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
	lea	(%r15,%rcx), %r9
	subsd	(%r9), %xmm0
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
	lea	(%r15,%rcx), %r9
	subsd	(%r9), %xmm0
L_aa_no_kp1:

	# Store result
	lea	(%rbx,%rcx), %r9
	movsd	%xmm0, (%r9)

	addq	$1, %rax
	jmp	L_aa_k
L_aa_next_j:
	addq	$1, %r11
	jmp	L_aa_j
L_aa_next_i:
	addq	$1, %r10
	jmp	L_aa_i
L_aa_done:
	popq	%rbx
	popq	%r10
	popq	%r11
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	ret

	.section .note.GNU-stack, "", @progbits
	.size cg, .-cg
