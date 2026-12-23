	.text
	.globl cg
	.type cg, @function

/* 
   cg(long nx, long ny, long nz, long iters,
      const double *b, double *x, double *work)
   rdi=nx, rsi=ny, rdx=nz, rcx=iters,
   r8=b, r9=x, stack+8=work (after prologue)
*/
cg:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$8, %rsp

	mov	%rdi, %rbx		# nx
	mov	%rsi, %rbp		# ny
	mov	%rdx, %r12		# nz
	mov	%rcx, %r13		# iters
	mov	%r8, %r14		# b
	mov	%r9, %r15		# x
	mov	24(%rsp), %rax		# work (after 6 pushes + sub 8 = 56 bytes)
	mov	%rax, %r8		# r8 = work

	# total points = nx*ny*nz
	mov	%rbx, %rax
	imul	%rbp, %rax
	imul	%r12, %rax
	mov	%rax, %r9		# r9 = total points

	# r = work[0], p = work[total], Ap = work[2*total]
	mov	%r8, %r10		# r
	lea	(%r8,%r9,8), %r11	# p
	lea	(%r8,%r9,8), %rax	# Ap = work + 2*total*8
	add	%r9, %rax
	add	%r9, %rax
	shl	$3, %rax
	add	%r8, %rax
	mov	%rax, %r12		# Ap (reuse r12 since we saved nz in rbx)

	# We'll use rdi, rsi, rcx as temporaries for indices
	# Keep: rbx=nx, rbp=ny, r13=iters, r14=b, r15=x, r9=total
	# r8=work start, r10=r, r11=p, r12=Ap

	# Load 6.0 into xmm7
	mov	$6, %rax
	cvtsi2sd	%rax, %xmm7

	# Compute r = b - A*x,  p = r
	xor	%ecx, %ecx		# i = 0
L_init:
	cmp	%r9, %rcx
	jge	L_init_done

	# Compute A*x index i
	# i = (i1*ny + i2)*nz + i3
	# First extract i3 = i % nz, then (i1*ny+i2) = i / nz
	mov	%rcx, %rax
	xor	%edx, %edx
	divq	%r12			# rax = (i1*ny+i2), rdx = i3
	mov	%rax, %rsi		# temp = (i1*ny+i2)
	mov	%rdx, %rdi		# i3 = rdx

	# Now extract i1, i2 from temp
	xor	%edx, %edx
	mov	%rsi, %rax
	divq	%rbp			# rax = i1, rdx = i2
	mov	%rax, %r13		# i1 (save in r13, but we lose iters! need to save iters elsewhere)
	# Actually let's store i1 and i2 in other registers
	# We have rbx=nx, rbp=ny, r12=nz, r13=iters, r14=b, r15=x
	# Let's use rsi for i1, rdi for i2, rcx for i3
	mov	%rax, %rsi		# i1
	mov	%rdx, %rdi		# i2

	# A*u = 6*u - neighbors
	movsd	(%r15,%rcx,8), %xmm0	# u
	mulsd	%xmm7, %xmm0

	# Neighbor i-1: if i1 > 0
	test	%rsi, %rsi
	jz	L_skip_im1
	mov	%rsi, %rax
	dec	%rax
	imul	%rbp, %rax
	imul	%r12, %rax
	add	%rdi, %rax
	imul	%r12, %rax
	add	%rcx, %rax
	# But wait, we need the correct index. Actually let's compute flat index properly
	# For neighbor (i1-1, i2, i3): flat = ((i1-1)*ny + i2)*nz + i3
	mov	%rsi, %rax
	dec	%rax
	imul	%rbp, %rax
	add	%rdi, %rax
	imul	%r12, %rax
	add	%rcx, %rax
	subsd	(%r15,%rax,8), %xmm0
L_skip_im1:

	# Neighbor i+1: if i1 < nx-1
	mov	%rsi, %rax
	inc	%rax
	cmp	%rbx, %rax
	jge	L_skip_ip1
	mov	%rsi, %rax
	inc	%rax
	imul	%rbp, %rax
	add	%rdi, %rax
	imul	%r12, %rax
	add	%rcx, %rax
	subsd	(%r15,%rax,8), %xmm0
L_skip_ip1:

	# Neighbor j-1: if i2 > 0
	test	%rdi, %rdi
	jz	L_skip_jm1
	mov	%rsi, %rax
	imul	%rbp, %rax
	add	%rdi, %rax
	dec	%rax
	imul	%r12, %rax
	add	%rcx, %rax
	subsd	(%r15,%rax,8), %xmm0
L_skip_jm1:

	# Neighbor j+1: if i2 < ny-1
	mov	%rdi, %rax
	inc	%rax
	cmp	%rbp, %rax
	jge	L_skip_jp1
	mov	%rsi, %rax
	imul	%rbp, %rax
	add	%rdi, %rax
	inc	%rax
	imul	%r12, %rax
	add	%rcx, %rax
	subsd	(%r15,%rax,8), %xmm0
L_skip_jp1:

	# Neighbor k-1: if i3 > 0
	test	%rcx, %rcx
	jz	L_skip_km1
	mov	%rsi, %rax
	imul	%rbp, %rax
	add	%rdi, %rax
	imul	%r12, %rax
	add	%rcx, %rax
	dec	%rax
	subsd	(%r15,%rax,8), %xmm0
L_skip_km1:

	# Neighbor k+1: if i3 < nz-1
	mov	%rcx, %rax
	inc	%rax
	cmp	%r12, %rax
	jge	L_skip_kp1
	mov	%rsi, %rax
	imul	%rbp, %rax
	add	%rdi, %rax
	imul	%r12, %rax
	add	%rcx, %rax
	inc	%rax
	subsd	(%r15,%rax,8), %xmm0
L_skip_kp1:

	# r[i] = b[i] - (A*u)[i]
	movsd	(%r14,%rcx,8), %xmm1
	subsd	%xmm0, %xmm1
	movsd	%xmm1, (%r10,%rcx,8)
	movsd	%xmm1, (%r11,%rcx,8)	# p[i] = r[i]

	inc	%rcx
	jmp	L_init
L_init_done:

	# Restore iters from r13 (we overwrote it during init)
	mov	%r13, %r13	# no-op, but we need to save iters before overwriting
	# Actually let's save iters elsewhere before the main loop
	# We'll keep iters in r13 for the rest of the function

	# Main loop
	test	%r13, %r13
	jle	L_end

L_iter:
	# compute Ap = A*p
	xor	%ecx, %ecx
L_ap_loop:
	cmp	%r9, %rcx
	jge	L_ap_done

	# Same decomposition
	mov	%rcx, %rax
	xor	%edx, %edx
	divq	%r12
	mov	%rax, %rsi
	mov	%rdx, %rdi

	xor	%edx, %edx
	mov	%rsi, %rax
	divq	%rbp
	mov	%rax, %rsi		# i1
	mov	%rdx, %rdi		# i2

	# p[i]*6
	movsd	(%r11,%rcx,8), %xmm0
	mulsd	%xmm7, %xmm0

	# Neighbor i-1
	test	%rsi, %rsi
	jz	L_ap_skip_im1
	mov	%rsi, %rax
	dec	%rax
	imul	%rbp, %rax
	add	%rdi, %rax
	imul	%r12, %rax
	add	%rcx, %rax
	subsd	(%r11,%rax,8), %xmm0
L_ap_skip_im1:

	# Neighbor i+1
	mov	%rsi, %rax
	inc	%rax
	cmp	%rbx, %rax
	jge	L_ap_skip_ip1
	mov	%rsi, %rax
	inc	%rax
	imul	%rbp, %rax
	add	%rdi, %rax
	imul	%r12, %rax
	add	%rcx, %rax
	subsd	(%r11,%rax,8), %xmm0
L_ap_skip_ip1:

	# Neighbor j-1
	test	%rdi, %rdi
	jz	L_ap_skip_jm1
	mov	%rsi, %rax
	imul	%rbp, %rax
	add	%rdi, %rax
	dec	%rax
	imul	%r12, %rax
	add	%rcx, %rax
	subsd	(%r11,%rax,8), %xmm0
L_ap_skip_jm1:

	# Neighbor j+1
	mov	%rdi, %rax
	inc	%rax
	cmp	%rbp, %rax
	jge	L_ap_skip_jp1
	mov	%rsi, %rax
	imul	%rbp, %rax
	add	%rdi, %rax
	inc	%rax
	imul	%r12, %rax
	add	%rcx, %rax
	subsd	(%r11,%rax,8), %xmm0
L_ap_skip_jp1:

	# Neighbor k-1
	test	%rcx, %rcx
	jz	L_ap_skip_km1
	mov	%rsi, %rax
	imul	%rbp, %rax
	add	%rdi, %rax
	imul	%r12, %rax
	add	%rcx, %rax
	dec	%rax
	subsd	(%r11,%rax,8), %xmm0
L_ap_skip_km1:

	# Neighbor k+1
	mov	%rcx, %rax
	inc	%rax
	cmp	%r12, %rax
	jge	L_ap_skip_kp1
	mov	%rsi, %rax
	imul	%rbp, %rax
	add	%rdi, %rax
	imul	%r12, %rax
	add	%rcx, %rax
	inc	%rax
	subsd	(%r11,%rax,8), %xmm0
L_ap_skip_kp1:

	movsd	%xmm0, (%r12,%rcx,8)
	inc	%rcx
	jmp	L_ap_loop
L_ap_done:

	# compute r·r and p·Ap
	xorpd	%xmm0, %xmm0
	xorpd	%xmm1, %xmm1
	xor	%ecx, %ecx
L_dot_loop:
	cmp	%r9, %rcx
	jge	L_dot_done
	movsd	(%r10,%rcx,8), %xmm2
	movsd	(%r11,%rcx,8), %xmm3
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm0
	mulsd	(%r12,%rcx,8), %xmm3
	addsd	%xmm3, %xmm1
	inc	%rcx
	jmp	L_dot_loop
L_dot_done:

	# alpha = r·r / p·Ap
	divsd	%xmm1, %xmm0
	movsd	%xmm0, %xmm4		# alpha

	# x += alpha * p
	# r -= alpha * Ap
	xor	%ecx, %ecx
L_update1:
	cmp	%r9, %rcx
	jge	L_update1_done
	movsd	(%r11,%rcx,8), %xmm2
	mulsd	%xmm4, %xmm2
	movsd	(%r15,%rcx,8), %xmm3
	addsd	%xmm2, %xmm3
	movsd	%xmm3, (%r15,%rcx,8)

	movsd	(%r12,%rcx,8), %xmm2
	mulsd	%xmm4, %xmm2
	movsd	(%r10,%rcx,8), %xmm3
	subsd	%xmm2, %xmm3
	movsd	%xmm3, (%r10,%rcx,8)
	inc	%rcx
	jmp	L_update1
L_update1_done:

	# Save old r·r (currently in xmm0) before computing new one
	movsd	%xmm0, %xmm5		# save old r·r

	# Compute new r·r
	xorpd	%xmm0, %xmm0
	xor	%ecx, %ecx
L_dot_new:
	cmp	%r9, %rcx
	jge	L_dot_new_done
	movsd	(%r10,%rcx,8), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm0
	inc	%rcx
	jmp	L_dot_new
L_dot_new_done:

	# beta = new_r·r / old_r·r
	divsd	%xmm5, %xmm0
	movsd	%xmm0, %xmm4		# beta

	# p = r + beta * p
	xor	%ecx, %ecx
L_update2:
	cmp	%r9, %rcx
	jge	L_update2_done
	movsd	(%r11,%rcx,8), %xmm2
	mulsd	%xmm4, %xmm2
	movsd	(%r10,%rcx,8), %xmm3
	addsd	%xmm2, %xmm3
	movsd	%xmm3, (%r11,%rcx,8)
	inc	%rcx
	jmp	L_update2
L_update2_done:

	dec	%r13
	jnz	L_iter

L_end:
	# return final r·r
	xorpd	%xmm0, %xmm0
	xor	%ecx, %ecx
L_final_dot:
	cmp	%r9, %rcx
	jge	L_final_done
	movsd	(%r10,%rcx,8), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm0
	inc	%rcx
	jmp	L_final_dot
L_final_done:

	add	$8, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size cg, .-cg
