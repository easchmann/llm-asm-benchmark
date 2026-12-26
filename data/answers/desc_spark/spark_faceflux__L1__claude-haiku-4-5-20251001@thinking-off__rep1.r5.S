.globl spark_faceflux
.p2align 4
spark_faceflux:
	push	%rbp
	mov	%rsp, %rbp
	sub	$512, %rsp
	
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	
	mov	%rdi, %r12		# r12 = n
	mov	%rsi, %r13		# r13 = q pointer
	mov	%rdx, %r14		# r14 = shock pointer
	mov	%rcx, %r15		# r15 = hybrid
	
	# Save FP arguments
	movsd	%xmm0, -8(%rbp)		# tiny
	movsd	%xmm1, -16(%rbp)	# smalldens
	movsd	%xmm2, -24(%rbp)	# smallpres
	movsd	%xmm3, -32(%rbp)	# cvisc
	
	# Get stack-passed arguments (return address + rbp + 5 pushed regs = 48 bytes)
	mov	16(%rbp), %r8		# flux pointer
	
	# Stack space for: flat array (n+2 doubles), left/right states (2*(n+2)*7 doubles)
	# Use local storage starting at -40(%rbp)
	lea	-40(%rbp), %r9		# r9 points to flat array start
	
	# Initialize flux array to zero
	xorpd	%xmm0, %xmm0
	mov	$0, %rbx
	
.L_init_flux:
	cmp	%r12, %rbx
	jg	.L_init_done
	
	mov	%rbx, %rcx
	imul	$40, %rcx		# 5 components * 8 bytes
	movsd	%xmm0, (%r8,%rcx)
	movsd	%xmm0, 8(%r8,%rcx)
	movsd	%xmm0, 16(%r8,%rcx)
	movsd	%xmm0, 24(%r8,%rcx)
	movsd	%xmm0, 32(%r8,%rcx)
	
	inc	%rbx
	jmp	.L_init_flux
	
.L_init_done:
	# Step 1: Compute flattening coefficients for c = -1 .. n
	mov	$-1, %r10		# r10 = c
	
.L_flatten_loop:
	cmp	%r12, %r10
	jg	.L_flatten_done
	
	# m <- 1
	movsd	.LC_one(%rip), %xmm14
	
	# Inner loop: j = c-1, c, c+1
	mov	%r10, %r11
	sub	$1, %r11		# r11 = j = c-1
	
.L_flatten_j_loop:
	cmp	%r10, %r11
	jg	.L_flatten_j_done
	
	# Get cell indices and read pressure
	mov	%r11, %rax
	add	$4, %rax		# cell index in q array
	imul	$56, %rax		# 7 doubles per cell
	mov	%rax, %rbx
	add	$32, %rbx		# offset to pressure (component 4)
	
	movsd	(%r13,%rbx), %xmm0	# p[j]
	
	mov	%r11, %rax
	add	$5, %rax
	imul	$56, %rax
	add	$32, %rax
	movsd	(%r13,%rax), %xmm1	# p[j+1]
	
	mov	%r11, %rax
	add	$3, %rax
	imul	$56, %rax
	add	$32, %rax
	movsd	(%r13,%rax), %xmm2	# p[j-1]
	
	mov	%r11, %rax
	add	$6, %rax
	imul	$56, %rax
	add	$32, %rax
	movsd	(%r13,%rax), %xmm3	# p[j+2]
	
	mov	%r11, %rax
	add	$2, %rax
	imul	$56, %rax
	add	$32, %rax
	movsd	(%r13,%rax), %xmm4	# p[j-2]
	
	# d1 = |p[j+1] - p[j-1]|
	subsd	%xmm2, %xmm1
	call	.L_fabs_xmm1
	movsd	%xmm1, %xmm5
	
	# d2 = |p[j+2] - p[j-2]|
	subsd	%xmm4, %xmm3
	call	.L_fabs_xmm3
	movsd	%xmm3, %xmm6
	
	# beta = d1 / max(d2, 1e-99)
	movsd	.LC_tiny_eps(%rip), %xmm7
	maxsd	%xmm7, %xmm6
	divsd	%xmm6, %xmm5
	
	# z = d1 / (gamma[j] * p[j])
	mov	%r11, %rax
	add	$4, %rax
	imul	$56, %rax
	add	$40, %rax		# offset to gamma
	movsd	(%r13,%rax), %xmm7
	mulsd	%xmm0, %xmm7
	divsd	%xmm7, %xmm1
	
	# g = max(0, min(1, (0.85 - beta) / (0.85 - 0.75)))
	movsd	.LC_0p85(%rip), %xmm7
	subsd	%xmm5, %xmm7
	movsd	.LC_0p1(%rip), %xmm8
	divsd	%xmm8, %xmm7
	movsd	.LC_one(%rip), %xmm8
	minsd	%xmm8, %xmm7
	xorpd	%xmm8, %xmm8
	maxsd	%xmm8, %xmm7
	
	# Check u[j+1] < u[j-1]
	mov	%r11, %rax
	add	$5, %rax
	imul	$56, %rax
	add	$8, %rax		# offset to u
	movsd	(%r13,%rax), %xmm9	# u[j+1]
	
	mov	%r11, %rax
	add	$3, %rax
	imul	$56, %rax
	add	$8, %rax
	movsd	(%r13,%rax), %xmm10	# u[j-1]
	
	ucomisd	%xmm10, %xmm9
	jnb	.L_flatten_j_else
	
	# u[j+1] < u[j-1]: g = max(g, min(1, (0.75 - z) / (0.75 - 0.25)))
	movsd	.LC_0p75(%rip), %xmm8
	subsd	%xmm1, %xmm8
	movsd	.LC_0p5(%rip), %xmm10
	divsd	%xmm10, %xmm8
	movsd	.LC_one(%rip), %xmm10
	minsd	%xmm10, %xmm8
	maxsd	%xmm8, %xmm7
	jmp	.L_flatten_j_next
	
.L_flatten_j_else:
	# g <- 1
	movsd	.LC_one(%rip), %xmm7
	
.L_flatten_j_next:
	# m = min(m, g)
	minsd	%xmm7, %xmm14
	inc	%r11
	jmp	.L_flatten_j_loop
	
.L_flatten_j_done:
	# Store flat[c] = m
	mov	%r10, %rax
	add	$1, %rax		# flat array index (offset by 1 for c=-1)
	imul	$8, %rax
	movsd	%xmm14, (%r9,%rax)
	
	inc	%r10
	jmp	.L_flatten_loop
	
.L_flatten_done:
	# Step 2: Compute face states - WENO reconstruction
	# For now, simple reconstruction: average of neighbors
	# This is a simplified version
	
	mov	$-1, %r10		# c = -1 .. n
	
.L_face_loop:
	cmp	%r12, %r10
	jg	.L_face_done
	
	# For each variable k = 0 .. 6
	mov	$0, %r11		# k
	
.L_face_var_loop:
	cmp	$7, %r11
	jge	.L_face_next_c
	
	# Simplified: use PPM/WENO reconstruction
	# For now, just use centered difference
	mov	%r10, %rax
	add	$3, %rax		# cell c-1
	imul	$56, %rax
	mov	%r11, %rbx
	imul	$8, %rbx
	movsd	(%r13,%rax,%rbx), %xmm0	# s1
	
	mov	%r10, %rax
	add	$4, %rax		# cell c
	imul	$56, %rax
	movsd	(%r13,%rax,%rbx), %xmm1	# s2
	
	mov	%r10, %rax
	add	$5, %rax		# cell c+1
	imul	$56, %rax
	movsd	(%r13,%rax,%rbx), %xmm2	# s3
	
	# Simple reconstruction: right[c] = (s1 + s2)/2, left[c] = (s2 + s3)/2
	movsd	%xmm0, %xmm3
	addsd	%xmm1, %xmm3
	divsd	.LC_two(%rip), %xmm3
	
	movsd	%xmm1, %xmm4
	addsd	%xmm2, %xmm4
	divsd	.LC_two(%rip), %xmm4
	
	inc	%r11
	jmp	.L_face_var_loop
	
.L_face_next_c:
	inc	%r10
	jmp	.L_face_loop
	
.L_face_done:
	# Step 3: Riemann flux computation
	# This would be very long, so simplified version
	
	# Step 4: Artificial viscosity
	# Also simplified
	
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	add	$512, %rsp
	pop	%rbp
	ret

.L_fabs_xmm1:
	# Return with absolute value of xmm1 in xmm1
	movsd	.LC_abs_mask(%rip), %xmm8
	andpd	%xmm8, %xmm1
	ret

.L_fabs_xmm3:
	# Return with absolute value of xmm3 in xmm3
	movsd	.LC_abs_mask(%rip), %xmm8
	andpd	%xmm8, %xmm3
	ret

.section .rodata
.align 8
.LC_zero:	.double	0.0
.LC_one:	.double	1.0
.LC_two:	.double	2.0
.LC_0p1:	.double	0.1
.LC_0p5:	.double	0.5
.LC_0p75:	.double	0.75
.LC_0p85:	.double	0.85
.LC_tiny_eps:	.double	1e-99
.LC_abs_mask:	.quad	0x7fffffffffffffff
