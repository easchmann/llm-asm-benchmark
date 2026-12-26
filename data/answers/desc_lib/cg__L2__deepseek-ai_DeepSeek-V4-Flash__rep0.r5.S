	.text
	.globl cg
	.type cg, @function

/* 
   cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)
   rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, stack -> work
   work size = 3*nx*ny*nz doubles.
*/
cg:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$8, %rsp

	/* Store arguments */
	movq	%rdi, %rbx		/* nx */
	movq	%rsi, %rbp		/* ny */
	movq	%rdx, %r13		/* nz */
	movq	%rcx, %r10		/* iters */

	/* N = nx*ny*nz */
	movq	%rbx, %rax
	imulq	%rbp, %rax
	imulq	%r13, %rax
	movq	%rax, %r12		/* N */

	/* Load work pointer from stack (after 6 pushes + sub 8 = 56 bytes) */
	movq	64(%rsp), %r14		/* work */

	/* r = work, p = work+N, Ap = work+2N */
	movq	%r14, %r15		/* r */
	leaq	(%r15,%r12,8), %r14	/* p = work + N*8 */
	leaq	(%r14,%r12,8), %r11	/* Ap = work + 2N*8 */

	/* Compute A*x into Ap = work+2N */
	movq	%r11, %rsi
	movq	%r9, %rdi
	call	apply_A

	/* r = b - Ap */
	movq	%r12, %rcx
	xorl	%eax, %eax
L_init_r:
	movsd	(%r8,%rax,8), %xmm0
	movsd	(%r11,%rax,8), %xmm1
	subsd	%xmm1, %xmm0
	movsd	%xmm0, (%r15,%rax,8)
	incq	%rax
	cmpq	%rcx, %rax
	jne	L_init_r

	/* p = r */
	movq	%r12, %rcx
	xorl	%eax, %eax
L_copy_r_to_p:
	movsd	(%r15,%rax,8), %xmm0
	movsd	%xmm0, (%r14,%rax,8)
	incq	%rax
	cmpq	%rcx, %rax
	jne	L_copy_r_to_p

	/* r0^T r0 */
	movq	%r15, %rdi
	movq	%r15, %rsi
	movq	%r12, %rdx
	call	dot_product
	movsd	%xmm0, %xmm15

	/* if iters == 0, return */
	testq	%r10, %r10
	jz	L_done

	/* Main loop */
	xorq	%r11, %r11		/* iter counter */
L_loop:
	/* A*p into Ap = work+2N */
	leaq	(%r15,%r12,16), %r11	/* Ap = work + 2N*8 */
	movq	%r14, %rdi
	movq	%r11, %rsi
	call	apply_A

	/* p^T A p */
	movq	%r14, %rdi
	movq	%r11, %rsi
	movq	%r12, %rdx
	call	dot_product
	movsd	%xmm0, %xmm14		/* denom */

	/* alpha = r^T r / denom */
	movsd	%xmm15, %xmm0
	divsd	%xmm14, %xmm0
	movsd	%xmm0, %xmm13		/* alpha */

	/* x += alpha * p */
	movq	%r12, %rcx
	xorl	%eax, %eax
L_update_x:
	movsd	(%r9,%rax,8), %xmm0
	movsd	(%r14,%rax,8), %xmm1
	mulsd	%xmm13, %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, (%r9,%rax,8)
	incq	%rax
	cmpq	%rcx, %rax
	jne	L_update_x

	/* r_new = r - alpha * Ap */
	movq	%r12, %rcx
	xorl	%eax, %eax
L_update_r:
	movsd	(%r15,%rax,8), %xmm0
	movsd	(%r11,%rax,8), %xmm1
	mulsd	%xmm13, %xmm1
	subsd	%xmm1, %xmm0
	movsd	%xmm0, (%r15,%rax,8)
	incq	%rax
	cmpq	%rcx, %rax
	jne	L_update_r

	/* new_r^T new_r */
	movq	%r15, %rdi
	movq	%r15, %rsi
	movq	%r12, %rdx
	call	dot_product
	movsd	%xmm0, %xmm12

	/* beta = new_r^T new_r / old_r^T old_r */
	movsd	%xmm12, %xmm0
	divsd	%xmm15, %xmm0
	movsd	%xmm0, %xmm11		/* beta */

	/* p = r_new + beta * p */
	movq	%r12, %rcx
	xorl	%eax, %eax
L_update_p:
	movsd	(%r15,%rax,8), %xmm0
	movsd	(%r14,%rax,8), %xmm1
	mulsd	%xmm11, %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, (%r14,%rax,8)
	incq	%rax
	cmpq	%rcx, %rax
	jne	L_update_p

	/* update r^T r */
	movsd	%xmm12, %xmm15

	incq	%r11
	cmpq	%r10, %r11
	jb	L_loop

L_done:
	/* return r^T r in xmm0 */
	movsd	%xmm15, %xmm0

	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size cg, .-cg

/* Helper: dot_product(rdi=x, rsi=y, rdx=N) -> sum x*y in xmm0 */
dot_product:
	xorpd	%xmm0, %xmm0
	movq	%rdx, %rcx
	testq	%rcx, %rcx
	jz	L_dot_end
	xorl	%eax, %eax
L_dot_loop:
	movsd	(%rdi,%rax,8), %xmm1
	movsd	(%rsi,%rax,8), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	incq	%rax
	cmpq	%rcx, %rax
	jne	L_dot_loop
L_dot_end:
	ret

/* Helper: apply_A(rdi=input, rsi=output)
   Computes A*input into output.
   Uses dimensions from rbx (nx), rbp (ny), r13 (nz), N in r12.
*/
apply_A:
	/* Save registers */
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rdi
	pushq	%rsi

	movq	%rdi, %r14		/* input */
	movq	%rsi, %r15		/* output */

	/* Zero output */
	movq	%r12, %rcx
	xorl	%eax, %eax
L_zero_out:
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, (%r15,%rax,8)
	incq	%rax
	cmpq	%rcx, %rax
	jne	L_zero_out

	/* Triple loop: i=0..nx-1, j=0..ny-1, k=0..nz-1 */
	xorq	%r8, %r8		/* i */
L_i:
	cmpq	%rbx, %r8
	jge	L_done_i
	xorq	%r9, %r9		/* j */
L_j:
	cmpq	%rbp, %r9
	jge	L_done_j
	xorq	%r10, %r10		/* k */
L_k:
	cmpq	%r13, %r10
	jge	L_done_k

	/* index = (i*ny + j)*nz + k */
	movq	%r8, %rax
	imulq	%rbp, %rax
	addq	%r9, %rax
	imulq	%r13, %rax
	addq	%r10, %rax		/* index */

	movq	%rax, %rcx		/* save index */

	/* value = 6 * in[index] */
	movsd	(%r14,%rcx,8), %xmm0
	movsd	%xmm0, %xmm1
	mulsd	%xmm0, %xmm1
	mulsd	%xmm0, %xmm0
	/* xmm0 = in^2, xmm1 = in^2, so 6*in = 6*xmm1 */
	movsd	%xmm1, %xmm0
	addsd	%xmm1, %xmm0
	addsd	%xmm1, %xmm0
	addsd	%xmm1, %xmm0
	addsd	%xmm1, %xmm0
	addsd	%xmm1, %xmm0

	/* neighbors */
	/* left (i-1) */
	cmpq	$0, %r8
	je	L_skip_left
	movq	%r8, %rdx
	decq	%rdx
	imulq	%rbp, %rdx
	addq	%r9, %rdx
	imulq	%r13, %rdx
	addq	%r10, %rdx
	movsd	(%r14,%rdx,8), %xmm1
	subsd	%xmm1, %xmm0
L_skip_left:

	/* right (i+1) */
	movq	%r8, %rdx
	incq	%rdx
	cmpq	%rbx, %rdx
	jge	L_skip_right
	imulq	%rbp, %rdx
	addq	%r9, %rdx
	imulq	%r13, %rdx
	addq	%r10, %rdx
	movsd	(%r14,%rdx,8), %xmm1
	subsd	%xmm1, %xmm0
L_skip_right:

	/* down (j-1) */
	cmpq	$0, %r9
	je	L_skip_down
	movq	%r8, %rdx
	imulq	%rbp, %rdx
	decq	%rdx
	imulq	%r13, %rdx
	addq	%r10, %rdx
	movsd	(%r14,%rdx,8), %xmm1
	subsd	%xmm1, %xmm0
L_skip_down:

	/* up (j+1) */
	movq	%r8, %rdx
	imulq	%rbp, %rdx
	incq	%rdx
	cmpq	%rbp, %rdx
	jge	L_skip_up
	imulq	%r13, %rdx
	addq	%r10, %rdx
	movsd	(%r14,%rdx,8), %xmm1
	subsd	%xmm1, %xmm0
L_skip_up:

	/* back (k-1) */
	cmpq	$0, %r10
	je	L_skip_back
	movq	%r8, %rdx
	imulq	%rbp, %rdx
	addq	%r9, %rdx
	imulq	%r13, %rdx
	decq	%rdx
	movsd	(%r14,%rdx,8), %xmm1
	subsd	%xmm1, %xmm0
L_skip_back:

	/* front (k+1) */
	movq	%r10, %rdx
	incq	%rdx
	cmpq	%r13, %rdx
	jge	L_skip_front
	movq	%r8, %rdx
	imulq	%rbp, %dx
	addq	%r9, %rdx
	imulq	%r13, %rdx
	addq	%r10, %rdx
	incq	%rdx
	movsd	(%r14,%rdx,8), %xmm1
	subsd	%xmm1, %xmm0
L_skip_front:

	/* store to output */
	movsd	%xmm0, (%r15,%rcx,8)

	incq	%r10
	jmp	L_k
L_done_k:
	incq	%r9
	jmp	L_j
L_done_j:
	incq	%r8
	jmp	L_i
L_done_i:

	popq	%rsi
	popq	%rdi
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size cg, .-cg
