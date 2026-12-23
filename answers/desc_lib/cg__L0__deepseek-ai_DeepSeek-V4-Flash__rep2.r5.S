	.text
	.globl	cg
	.type	cg, @function

// Function: cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)
// Registers:
//   rdi = nx, rsi = ny, rdx = nz, rcx = iters
//   r8  = b, r9 = x, stack+8 = work (after pushing 6 registers + sub 8)

cg:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	subq	$8, %rsp

	movq	%rdi, %r12		// nx
	movq	%rsi, %r13		// ny
	movq	%rdx, %r14		// nz
	movq	%rcx, %r15		// iters
	movq	%r8, %rbx		// b
	movq	%r9, %rbp		// x
	movq	56(%rsp), %r10		// work (8 bytes for each push + 8 sub = 56)

	// n = nx * ny * nz
	movq	%r12, %rax
	imulq	%r13, %rax
	imulq	%r14, %rax
	movq	%rax, %r11		// n

	// Save n for later use
	movq	%r11, %r14		// n copied to r14 (we'll keep nz in another place)
	movq	%r12, %r13		// nx to r13 (keep ny in stack later?)
	// Better: keep original values in caller-saved, but we'll use:
	movq	%r12, -8(%rsp)		// save nx
	movq	%r13, %r12		// ny to r12
	movq	%r14, %r13		// nz to r13
	movq	%r11, %r14		// n to r14

	// work pointers
	movq	%r10, %rbx		// r  = work (reuse rbx for r)
	leaq	(%r10,%r14,8), %r9	// p  = work + n
	leaq	(%r9,%r14,8), %rcx	// q  = work + 2n

	// Save pointers for later use
	movq	%rcx, -16(%rsp)		// save q pointer
	movq	%r9, -24(%rsp)		// save p pointer

	// apply(nx, ny, nz, x, q)
	movq	-8(%rsp), %rdi		// nx
	movq	%r12, %rsi		// ny
	movq	%r13, %rdx		// nz
	movq	%rbp, %rcx		// u = x
	movq	%rcx, %r8		// v = q (we already have q in rcx, but need to pass v)
	movq	-16(%rsp), %r8		// q = work + 2n
	call	apply_op

	// r[i] = b[i] - q[i];  p[i] = r[i]
	xorl	%eax, %eax
init_loop:
	cmpq	%r14, %rax
	jge	init_done
	movsd	(%rbx,%rax,8), %xmm0	// b[i]
	movq	-16(%rsp), %rdx
	movsd	(%rdx,%rax,8), %xmm1	// q[i]
	subsd	%xmm1, %xmm0
	movsd	%xmm0, (%rbx,%rax,8)	// r[i]
	movq	-24(%rsp), %rdx
	movsd	%xmm0, (%rdx,%rax,8)	// p[i]
	incq	%rax
	jmp	init_loop
init_done:

	// rr = dot(n, r, r)
	movq	%r14, %rdi
	movq	%rbx, %rsi
	movq	%rbx, %rdx
	call	dot_op
	movsd	%xmm0, %xmm15		// rr

	// Main iterations
	testq	%r15, %r15
	jle	done

iter_loop:
	// apply(nx, ny, nz, p, q)
	movq	-8(%rsp), %rdi		// nx
	movq	%r12, %rsi		// ny
	movq	%r13, %rdx		// nz
	movq	-24(%rsp), %rcx	// p
	movq	-16(%rsp), %r8		// q
	call	apply_op

	// alpha = rr / dot(n, p, q)
	movq	%r14, %rdi
	movq	-24(%rsp), %rsi	// p
	movq	-16(%rsp), %rdx	// q
	call	dot_op
	movsd	%xmm15, %xmm1
	divsd	%xmm0, %xmm1
	movsd	%xmm1, %xmm14		// alpha

	// x[i] += alpha * p[i];  r[i] -= alpha * q[i]
	xorl	%eax, %eax
update_xr:
	cmpq	%r14, %rax
	jge	update_xr_done
	movsd	(%rbp,%rax,8), %xmm0	// x[i]
	movq	-24(%rsp), %rdx
	movsd	(%rdx,%rax,8), %xmm1	// p[i]
	mulsd	%xmm14, %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, (%rbp,%rax,8)

	movsd	(%rbx,%rax,8), %xmm0	// r[i]
	movq	-16(%rsp), %rdx
	movsd	(%rdx,%rax,8), %xmm2	// q[i]
	mulsd	%xmm14, %xmm2
	subsd	%xmm2, %xmm0
	movsd	%xmm0, (%rbx,%rax,8)
	incq	%rax
	jmp	update_xr
update_xr_done:

	// rr_new = dot(n, r, r)
	movq	%r14, %rdi
	movq	%rbx, %rsi
	movq	%rbx, %rdx
	call	dot_op
	movsd	%xmm0, %xmm13		// rr_new

	// beta = rr_new / rr
	divsd	%xmm15, %xmm13
	movsd	%xmm13, %xmm12		// beta

	// rr = rr_new
	movsd	%xmm13, %xmm15

	// p[i] = r[i] + beta * p[i]
	xorl	%eax, %eax
update_p:
	cmpq	%r14, %rax
	jge	update_p_done
	movsd	(%rbx,%rax,8), %xmm0	// r[i]
	movq	-24(%rsp), %rdx
	movsd	(%rdx,%rax,8), %xmm1	// p[i]
	mulsd	%xmm12, %xmm1
	addsd	%xmm1, %xmm0
	movq	-24(%rsp), %rdx
	movsd	%xmm0, (%rdx,%rax,8)
	incq	%rax
	jmp	update_p
update_p_done:

	decq	%r15
	jnz	iter_loop

done:
	movsd	%xmm15, %xmm0		// return rr
	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	cg, .-cg

// Helper: apply(nx, ny, nz, u, v)
// rdi=nx, rsi=ny, rdx=nz, rcx=u, r8=v
apply_op:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	movq	%rdi, %r12		// nx
	movq	%rsi, %r13		// ny
	movq	%rdx, %r14		// nz
	movq	%rcx, %rbp		// u
	movq	%r8, %rbx		// v

	// ny*nz
	movq	%r13, %rax
	imulq	%r14, %rax
	movq	%rax, %r15		// ny*nz

	// Outer loops: i=0..nx-1, j=0..ny-1, k=0..nz-1
	xorl	%r8d, %r8d		// i
i_loop:
	cmpq	%r12, %r8
	jge	apply_done
	xorl	%r9d, %r9d		// j
j_loop:
	cmpq	%r13, %r9
	jge	i_next
	// index c = (i*ny+j)*nz + k
	movq	%r8, %rax
	imulq	%r13, %rax
	addq	%r9, %rax
	imulq	%r14, %rax
	movq	%rax, %r10		// c base (without k)
	xorl	%r11d, %r11d		// k
k_loop:
	cmpq	%r14, %r11
	jge	j_next
	leaq	(%r10,%r11), %rax	// c = base + k
	movsd	(%rbp,%rax,8), %xmm0	// u[c]
	// 6*u[c] via add
	movsd	%xmm0, %xmm1
	addsd	%xmm1, %xmm0
	addsd	%xmm1, %xmm0
	addsd	%xmm1, %xmm0
	addsd	%xmm1, %xmm0
	addsd	%xmm1, %xmm0

	// i>0
	testq	%r8, %r8
	je	skip_left
	movq	%rbp, %rcx
	subq	%r15, %rcx		// u + (c - ny*nz)
	movsd	(%rcx,%rax,8), %xmm1
	subsd	%xmm1, %xmm0
skip_left:
	// i < nx-1
	leaq	-1(%r12), %rdx
	cmpq	%rdx, %r8
	jge	skip_right
	movq	%rbp, %rcx
	addq	%r15, %rcx
	movsd	(%rcx,%rax,8), %xmm1
	subsd	%xmm1, %xmm0
skip_right:
	// j>0
	testq	%r9, %r9
	je	skip_up
	movq	%rbp, %rcx
	subq	%r14, %rcx
	movsd	(%rcx,%rax,8), %xmm1
	subsd	%xmm1, %xmm0
skip_up:
	// j < ny-1
	leaq	-1(%r13), %rdx
	cmpq	%rdx, %r9
	jge	skip_down
	movq	%rbp, %rcx
	addq	%r14, %rcx
	movsd	(%rcx,%rax,8), %xmm1
	subsd	%xmm1, %xmm0
skip_down:
	// k>0
	testq	%r11, %r11
	je	skip_back
	movsd	-8(%rbp,%rax,8), %xmm1
	subsd	%xmm1, %xmm0
skip_back:
	// k < nz-1
	leaq	-1(%r14), %rdx
	cmpq	%rdx, %r11
	jge	skip_front
	movsd	8(%rbp,%rax,8), %xmm1
	subsd	%xmm1, %xmm0
skip_front:
	movsd	%xmm0, (%rbx,%rax,8)	// v[c] = s
	incq	%r11
	jmp	k_loop
j_next:
	incq	%r9
	jmp	j_loop
i_next:
	incq	%r8
	jmp	i_loop
apply_done:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

// Helper: dot(long n, const double *a, const double *b)
dot_op:
	movq	%rdi, %rcx
	movq	%rsi, %rdx
	movq	%rdx, %rsi
	xorl	%eax, %eax
	xorpd	%xmm0, %xmm0
dot_loop:
	cmpq	%rcx, %rax
	jge	dot_done
	movsd	(%rdx,%rax,8), %xmm1
	movsd	(%rsi,%rax,8), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	incq	%rax
	jmp	dot_loop
dot_done:
	ret

	.section	.note.GNU-stack,"",@progbits
