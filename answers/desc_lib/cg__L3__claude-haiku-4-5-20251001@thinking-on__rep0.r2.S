.section .rodata
.align 8
const_6:
    .double 6.0
const_m1:
    .double -1.0

.globl cg
cg:
	pushq %rbp
	movq %rsp, %rbp
	subq $120, %rsp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	
	# Save parameters
	movq %rdi, %r15        # r15 = nx
	movq %rsi, %r14        # r14 = ny
	movq %rdx, %r13        # r13 = nz
	movq %rcx, %r12        # r12 = iters
	movq %r8, %r11         # r11 = b
	movq %r9, %r10         # r10 = x
	movq 16(%rbp), %r9     # r9 = work
	
	# Compute npts = nx*ny*nz
	movq %r15, %rax
	imulq %r14, %rax
	imulq %r13, %rax
	movq %rax, %r8         # r8 = npts
	
	# Setup work array pointers
	movq %r9, %rbx         # rbx = r (residual)
	leaq (%r9,%r8,8), %rcx
	movq %rcx, -8(%rbp)    # p_ptr
	leaq (%rcx,%r8,8), %rcx
	movq %rcx, -16(%rbp)   # Ap_ptr
	
	# Save additional values
	movq %r8, -24(%rbp)    # npts
	movq %r15, -32(%rbp)   # nx
	movq %r14, -40(%rbp)   # ny
	movq %r13, -48(%rbp)   # nz
	movq %r12, -56(%rbp)   # iters
	movq %r11, -64(%rbp)   # b
	movq %r10, -72(%rbp)   # x
	movq %rbx, -80(%rbp)   # r_ptr
	
	# Compute initial r = b - A*x
	movq %r10, %rdi        # x
	movq %rbx, %rsi        # r (destination)
	call apply_laplacian_cg
	
	# Now: r = b - r (element-wise subtraction)
	movq -24(%rbp), %rcx   # npts
	movq %r11, %rsi        # b
	movq %rbx, %rdi        # r
	xorq %r8, %r8
.subtract_loop:
	cmpq %rcx, %r8
	jge .subtract_done
	movsd (%rsi,%r8,8), %xmm0
	subsd (%rdi,%r8,8), %xmm0
	movsd %xmm0, (%rdi,%r8,8)
	incq %r8
	jmp .subtract_loop
.subtract_done:
	
	# Copy r to p
	movq -24(%rbp), %rcx   # npts
	movq %rbx, %rsi        # r
	movq -8(%rbp), %rdi    # p_ptr
	xorq %r8, %r8
.copy_loop:
	cmpq %rcx, %r8
	jge .copy_done
	movsd (%rsi,%r8,8), %xmm0
	movsd %xmm0, (%rdi,%r8,8)
	incq %r8
	jmp .copy_loop
.copy_done:
	
	# Main CG iterations
	xorl %r12d, %r12d      # iteration counter
.cg_loop:
	cmpl -56(%rbp), %r12d
	jge .cg_done
	
	# Compute A*p, store in Ap
	movq -8(%rbp), %rdi    # p
	movq -16(%rbp), %rsi   # Ap
	call apply_laplacian_cg
	
	# Compute r.r
	movq %rbx, %rsi        # r
	call dot_product
	movsd %xmm0, -88(%rbp) # save old r.r
	
	# Compute p.(A*p)
	movq -8(%rbp), %rsi    # p
	movq -16(%rbp), %rdi   # Ap
	call dot_product_two
	movsd %xmm0, %xmm1     # xmm1 = p.(Ap)
	
	# Compute alpha = r.r / p.(A*p)
	movsd -88(%rbp), %xmm0
	divsd %xmm1, %xmm0     # alpha in xmm0
	movsd %xmm0, -96(%rbp) # save alpha
	
	# Update x = x + alpha*p
	movq -8(%rbp), %rsi    # p
	movsd %xmm0, %xmm1     # alpha
	movq -72(%rbp), %rdi   # x
	call saxpy_add
	
	# Update r = r - alpha*(A*p)
	movq -16(%rbp), %rsi   # Ap
	movsd -96(%rbp), %xmm1
	movsd const_m1(%rip), %xmm0
	mulsd %xmm0, %xmm1     # negate alpha
	movq %rbx, %rdi        # r
	call saxpy_add
	
	# Compute new r.r
	movq %rbx, %rsi        # r
	call dot_product
	movsd %xmm0, %xmm2     # new r.r in xmm2
	
	# Compute beta = new_r.r / old_r.r
	movsd %xmm2, %xmm0
	divsd -88(%rbp), %xmm0
	movsd %xmm0, -96(%rbp) # save beta
	
	# Update p = r + beta*p
	movq -8(%rbp), %rsi    # p
	movsd -96(%rbp), %xmm1
	movq %rbx, %rdi        # r
	call saxpy_add_reverse
	
	incl %r12d
	jmp .cg_loop
	
.cg_done:
	# Compute and return final r.r
	movq %rbx, %rsi        # r
	call dot_product
	
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	leave
	ret

# Apply Laplacian: y = A*x
# rdi = x, rsi = y
apply_laplacian_cg:
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	
	movq %rdi, %r15        # x
	movq %rsi, %r14        # y
	movq -24(%rbp), %r13   # npts
	movq -32(%rbp), %r12   # nx
	movq -40(%rbp), %r11   # ny
	movq -48(%rbp), %r10   # nz
	
	# Initialize y to 0
	xorq %r8, %r8
.init_loop:
	cmpq %r13, %r8
	jge .init_done
	xorpd %xmm0, %xmm0
	movsd %xmm0, (%r14,%r8,8)
	incq %r8
	jmp .init_loop
	
.init_done:
	# Iterate over all grid points
	xorq %rbx, %rbx        # i = 0
.loop_i:
	cmpq %r12, %rbx
	jge .done_laplacian
	
	xorq %r8, %r8          # j = 0
.loop_j:
	cmpq %r11, %r8
	jge .done_j
	
	xorq %r9, %r9          # k = 0
.loop_k:
	cmpq %r10, %r9
	jge .done_k
	
	# Compute index = (i*ny + j)*nz + k
	movq %rbx, %rax
	imulq %r11, %rax
	addq %r8, %rax
	imulq %r10, %rax
	addq %r9, %rax         # rax = index
	
	# y[index] = 6*x[index] - sum of neighbors
	movsd (%r15,%rax,8), %xmm0
	movsd const_6(%rip), %xmm1
	mulsd %xmm1, %xmm0
	
	# Subtract neighbors
	# i-1
	cmpq $0, %rbx
	je .skip_im1
	movq %rbx, %rcx
	decq %rcx
	imulq %r11, %rcx
	addq %r8, %rcx
	imulq %r10, %rcx
	addq %r9, %rcx
	subsd (%r15,%rcx,8), %xmm0
.skip_im1:
	
	# i+1
	movq %rbx, %rcx
	incq %rcx
	cmpq %r12, %rcx
	jge .skip_ip1
	imulq %r11, %rcx
	addq %r8, %rcx
	imulq %r10, %rcx
	addq %r9, %rcx
	subsd (%r15,%rcx,8), %xmm0
.skip_ip1:
	
	# j-1
	cmpq $0, %r8
	je .skip_jm1
	movq %rbx, %rcx
	imulq %r11, %rcx
	addq %r8, %rcx
	decq %rcx
	imulq %r10, %rcx
	addq %r9, %rcx
	subsd (%r15,%rcx,8), %xmm0
.skip_jm1:
	
	# j+1
	movq %r8, %rcx
	incq %rcx
	cmpq %r11, %rcx
	jge .skip_jp1
	movq %rbx, %rcx
	imulq %r11, %rcx
	addq %r8, %rcx
	incq %rcx
	imulq %r10, %rcx
	addq %r9, %rcx
	subsd (%r15,%rcx,8), %xmm0
.skip_jp1:
	
	# k-1
	cmpq $0, %r9
	je .skip_km1
	movq %rbx, %rcx
	imulq %r11, %rcx
	addq %r8, %rcx
	imulq %r10, %rcx
	addq %r9, %rcx
	decq %rcx
	subsd (%r15,%rcx,8), %xmm0
.skip_km1:
	
	# k+1
	movq %r9, %rcx
	incq %rcx
	cmpq %r10, %rcx
	jge .skip_kp1
	movq %rbx, %rcx
	imulq %r11, %rcx
	addq %r8, %rcx
	imulq %r10, %rcx
	addq %r9, %rcx
	incq %rcx
	subsd (%r15,%rcx,8), %xmm0
.skip_kp1:
	
	movsd %xmm0, (%r14,%rax,8)
	
	incq %r9
	jmp .loop_k
.done_k:
	incq %r8
	jmp .loop_j
.done_j:
	incq %rbx
	jmp .loop_i
	
.done_laplacian:
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	leave
	ret

# Dot product with itself: rsi = array, result in xmm0
dot_product:
	xorpd %xmm0, %xmm0
	xorq %rcx, %rcx
	movq -24(%rbp), %r8    # npts
.dot_loop:
	cmpq %r8, %rcx
	jge .dot_done
	movsd (%rsi,%rcx,8), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	incq %rcx
	jmp .dot_loop
.dot_done:
	ret

# Dot product of two arrays: rsi = array1, rdi = array2, result in xmm0
dot_product_two:
	xorpd %xmm0, %xmm0
	xorq %rcx, %rcx
	movq -24(%rbp), %r8    # npts
.dot2_loop:
	cmpq %r8, %rcx
	jge .dot2_done
	movsd (%rsi,%rcx,8), %xmm1
	mulsd (%rdi,%rcx,8), %xmm1
	addsd %xmm1, %xmm0
	incq %rcx
	jmp .dot2_loop
.dot2_done:
	ret

# SAXPY: y = y + alpha*x
# rdi = y, rsi = x, xmm1 = alpha
saxpy_add:
	movq -24(%rbp), %r8    # npts
	xorq %rcx, %rcx
.saxpy_loop:
	cmpq %r8, %rcx
	jge .saxpy_done
	movsd (%rsi,%rcx,8), %xmm0
	mulsd %xmm1, %xmm0
	addsd (%rdi,%rcx,8), %xmm0
	movsd %xmm0, (%rdi,%rcx,8)
	incq %rcx
	jmp .saxpy_loop
.saxpy_done:
	ret

# SAXPY reverse: y = x + alpha*y (for p = r + beta*p)
# rdi = target(r), rsi = source(p), xmm1 = beta
saxpy_add_reverse:
	movq -24(%rbp), %r8    # npts
	xorq %rcx, %rcx
.saxpy_rev_loop:
	cmpq %r8, %rcx
	jge .saxpy_rev_done
	movsd (%rsi,%rcx,8), %xmm0
	mulsd %xmm1, %xmm0
	addsd (%rdi,%rcx,8), %xmm0
	movsd %xmm0, (%rsi,%rcx,8)
	incq %rcx
	jmp .saxpy_rev_loop
.saxpy_rev_done:
	ret
