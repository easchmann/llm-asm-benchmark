	.text
	.globl cg
	.type cg, @function

/* 
   cg(long nx, long ny, long nz, long iters,
      const double *b, double *x, double *work)
   rdi=nx, rsi=ny, rdx=nz, rcx=iters,
   r8=b, r9=x, stack+8=work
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
	mov	16(%rsp), %rax		# work (after pushes + sub)
	mov	%rax, %r8		# r8 = work

	# total points = nx*ny*nz
	mov	%rbx, %rax
	imul	%rbp, %rax
	imul	%r12, %rax
	mov	%rax, %r9		# r9 = total points

	# r = work[0], p = work[total], Ap = work[2*total]
	# (total = r9)
	mov	%r8, %r10		# r
	lea	(%r8,%r9,8), %r11	# p
	lea	(%r8,%r9,16), %r12	# Ap

	# Compute r = b - A*x,  p = r
	xor	%ecx, %ecx		# i = 0
L_init:
	cmp	%r9, %rcx
	jge	L_init_done

	# Compute A*x index i
	mov	%rcx, %rax
	# index decomposition: i = (i1*ny + i2)*nz + i3
	xor	%edx, %edx
	div	%r12			# eax = (i1*ny + i2), edx = i3
	mov	%rax, %rsi		# temp = (i1*ny + i2)
	mov	%edx, %edi		# i3 = edx

	xor	%edx, %edx
	mov	%rsi, %rax
	div	%rbp			# eax = i1, edx = i2
	mov	%rax, %r13		# i1
	mov	%rdx, %r14		# i2

	# A*u = 6*u - neighbors
	movsd	(%r15,%rcx,8), %xmm0	# u
	mulsd	$6.0, %xmm0
	# neighbor i-1
	test	%r13, %r13
	jz	L_skip_im1
	# index (i1-1, i2, i3)
	mov	%r13, %rax
	dec	%rax
	imul	%rbp, %rax
	imul	%r12, %rax
	add	%r14, %rax
	imul	%r12, %rax
	add	%rdi, %rax
	subsd	(%r15,%rax,8), %xmm0
L_skip_im1:
	# neighbor i+1
	mov	%r13, %rax
	inc	%rax
	cmp	%rbx, %rax
	jge	L_skip_ip1
	imul	%rbp, %rax
	imul	%r12, %rax
	add	%r14, %rax
	imul	%r12, %rax
	add	%rdi, %rax
	subsd	(%r15,%rax,8), %xmm0
L_skip_ip1:
	# neighbor j-1
	test	%r14, %r14
	jz	L_skip_jm1
	mov	%r13, %rax
	imul	%rbp, %rax
	dec	%rax
	imul	%r12, %rax
	add	%rdi, %rax
	subsd	(%r15,%rax,8), %xmm0
L_skip_jm1:
	# neighbor j+1
	mov	%r14, %rax
	inc	%rax
	cmp	%rbp, %rax
	jge	L_skip_jp1
	mov	%r13, %rax
	imul	%rbp, %rax
	add	%rax, %rax		# multiply by 2? fix:
	# actually need index (i1, i2+1, i3)
	mov	%r13, %rax
	imul	%rbp, %rax
	add	%r14, %rax
	inc	%rax
	imul	%r12, %rax
	add	%rdi, %rax
	subsd	(%r15,%rax,8), %xmm0
L_skip_jp1:
	# neighbor k-1
	test	%rdi, %rdi
	jz	L_skip_km1
	mov	%r13, %rax
	imul	%rbp, %rax
	add	%r14, %rax
	imul	%r12, %rax
	add	%rdi, %rax
	dec	%rax
	subsd	(%r15,%rax,8), %xmm0
L_skip_km1:
	# neighbor k+1
	mov	%rdi, %rax
	inc	%rax
	cmp	%r12, %rax
	jge	L_skip_kp1
	mov	%r13, %rax
	imul	%rbp, %rax
	add	%r14, %rax
	imul	%r12, %rax
	add	%rdi, %rax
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

	# Main loop
	test	%r13, %r13
	jle	L_end

L_iter:
	# compute Ap = A*p
	xor	%ecx, %ecx
L_ap_loop:
	cmp	%r9, %rcx
	jge	L_ap_done

	# same as A*x but for p
	mov	%rcx, %rax
	xor	%edx, %edx
	div	%r12
	mov	%rax, %rsi
	mov	%edx, %edi

	xor	%edx, %edx
	mov	%rsi, %rax
	div	%rbp
	mov	%rax, %r13
	mov	%rdx, %r14

	movsd	(%r11,%rcx,8), %xmm0
	mulsd	$6.0, %xmm0

	test	%r13, %r13
	jz	L_ap_skip_im1
	mov	%r13, %rax
	dec	%rax
	imul	%rbp, %rax
	imul	%r12, %rax
	add	%r14, %rax
	imul	%r12, %rax
	add	%rdi, %rax
	subsd	(%r11,%rax,8), %xmm0
L_ap_skip_im1:

	mov	%r13, %rax
	inc	%rax
	cmp	%rbx, %rax
	jge	L_ap_skip_ip1
	imul	%rbp, %rax
	imul	%r12, %rax
	add	%r14, %rax
	imul	%r12, %rax
	add	%rdi, %rax
	subsd	(%r11,%rax,8), %xmm0
L_ap_skip_ip1:

	test	%r14, %r14
	jz	L_ap_skip_jm1
	mov	%r13, %rax
	imul	%rbp, %rax
	dec	%rax
	imul	%r12, %rax
	add	%rdi, %rax
	subsd	(%r11,%rax,8), %xmm0
L_ap_skip_jm1:

	mov	%r14, %rax
	inc	%rax
	cmp	%rbp, %rax
	jge	L_ap_skip_jp1
	mov	%r13, %rax
	imul	%rbp, %rax
	add	%r14, %rax
	inc	%rax
	imul	%r12, %rax
	add	%rdi, %rax
	subsd	(%r11,%rax,8), %xmm0
L_ap_skip_jp1:

	test	%rdi, %rdi
	jz	L_ap_skip_km1
	mov	%r13, %rax
	imul	%rbp, %rax
	add	%r14, %rax
	imul	%r12, %rax
	add	%rdi, %rax
	dec	%rax
	subsd	(%r11,%rax,8), %xmm0
L_ap_skip_km1:

	mov	%rdi, %rax
	inc	%rax
	cmp	%r12, %rax
	jge	L_ap_skip_kp1
	mov	%r13, %rax
	imul	%rbp, %rax
	add	%r14, %rax
	imul	%r12, %rax
	add	%rdi, %rax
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

	# beta = new_r·r / old_r·r
	# old_r·r is in xmm0 (but it got overwritten) — save it:
	# Actually we need old r·r before updating r, so save it early:
	# At this point xmm0 has old r·r (computed earlier)
	# We'll recompute new r·r after the update:
	movsd	%xmm0, %xmm5		# save old r·r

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

	divsd	%xmm5, %xmm0		# beta = new_r·r / old_r·r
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
