	.text
	.globl cg
	.type cg, @function

/* 
   cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)
   rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, stack -> work
   work size = 3*nx*ny*nz doubles.

   Lay out work as:
     work[0 .. N-1]         -> r
     work[N .. 2N-1]        -> p
     work[2N .. 3N-1]       -> Ap (temporary)
*/
cg:
	/* Save callee-saved registers */
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$8, %rsp

	/* Store original arguments in callee-saved */
	movq	%rdi, %rbx		/* nx */
	movq	%rsi, %rbp		/* ny */
	movq	%rdx, %r13		/* nz */
	movq	%rcx, %r10		/* iters */

	/* N = nx*ny*nz */
	movq	%rbx, %rax
	imulq	%rbp, %rax
	imulq	%r13, %rax
	movq	%rax, %r12		/* N */

	/* r = work, p = work+N, Ap = work+2N */
	movq	24(%rsp), %r14		/* work pointer at stack+8+? already offset correctly */
	/* At this point: after 6 pushes + sub 8, rsp points to saved rbx.
	   Original stack arg was at rsp_orig + 8.  We have pushed 6*8 + 8 = 56 bytes.
	   So current rsp + 64 = original arg. */
	movq	64(%rsp), %r14		/* work */

	movq	%r14, %r15		/* r15 = r = work */
	addq	%r12, %r14		/* r14 = p = work + N */
	movq	%r14, %rbp2		/* but rbp is in use? We'll keep r14 as p */
	/* Actually we use r14 for p, r15 for r */
	addq	%r12, %r14		/* r14 = Ap = work + 2N (but we still need p later) */
	movq	%r14, %rax		/* save Ap pointer in rax (temporary) */
	subq	%r12, %r14		/* r14 = p again */
	movq	%r15, %r14		/* We'll just keep p in r14, r in r15, Ap computed as work+2N when needed */

	/* Final mapping: 
	   r15 = r 
	   r14 = p 
	   work+2N = Ap (compute as r15 + 2*N each time)
	*/
	movq	%r15, %r14
	addq	%r12, %r14		/* p = r + N */
	movq	%r14, %rbp2		/* store p in a spare (but rbp is ny – we'll just use r14) */
	addq	%r12, %r14		/* r14 = Ap = r + 2N (temporary anchor) */
	/* We'll consistently use r15 for r, r14 for Ap, and we need p -> we'll compute as r15 + N */
	movq	%r15, %r14
	addq	%r12, %r14
	movq	%r14, %rsi		/* rsi = p (just for now) */
	/* But we'll manage by storing p separately. Let's do:

	   r = work
	   p = work+N
	   Ap = work+2N

	   We'll store:
	   r15 = r (work)
	   r14 = p (work+N)
	   r13 already has nz (cannot reuse).  We'll just add N each time for Ap: 
	   Ap = r15 + 2*N.
	*/
	movq	%r15, %r14
	addq	%r12, %r14		/* r14 = p */
	movq	%r15, %rbp3		/* rbp3 = r (we use rbp as ny, but we'll use explicit offsets) */

	/* Actually we mis-assigned rbp. Let's just restore rbp = ny, and use r11 for Ap pointer. */
	movq	%rsi, %rbp		/* ny – restore (was clobbered?) */
	/* We'll now be careful.  Save dimensions already in rbx, rbp, r13. */

	/* Step 1: compute A*x into Ap = work+2N */
	leaq	0(,%r12,8), %rax
	leaq	(%r15,%rax,2), %rdx	/* rdx = Ap = r + 2*N */
	/* input: x = r9 */
	call	apply_A

	/* r = b - Ap */
	movq	%r12, %rcx
	xorl	%eax, %eax
L_init_r:
	vmovsd	(%r8,%rax,8), %xmm0
	vmovsd	(%rdx,%rax,8), %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r15,%rax,8)
	incq	%rax
	cmpq	%rcx, %rax
	jne	L_init_r

	/* p = r */
	movq	%r12, %rcx
	xorl	%eax, %eax
L_copy_r_to_p:
	vmovsd	(%r15,%rax,8), %xmm0
	vmovsd	%xmm0, (%r14,%rax,8)
	incq	%rax
	cmpq	%rcx, %rax
	jne	L_copy_r_to_p

	/* r0^T r0 */
	call	dot_product		/* rdi=r, rsi=r, rdx=N -> xmm0 */
	vmovsd	%xmm0, %xmm15

	/* if iters == 0, return */
	testq	%r10, %r10
	jz	L_done

	/* Main loop */
	xorq	%r11, %r11		/* iter = 0 */
L_loop:
	/* A*p into Ap = r+2N */
	leaq	0(,%r12,8), %rax
	leaq	(%r15,%rax,2), %rdx	/* Ap */
	/* input: p = r14 */
	movq	%r14, %rdi
	movq	%rdx, %rsi
	call	apply_A

	/* p^T A p */
	movq	%r14, %rdi
	movq	%rdx, %rsi
	movq	%r12, %rdx
	call	dot_product
	vmovsd	%xmm0, %xmm14		/* denom */

	/* alpha = r^T r / denom */
	vmovsd	%xmm15, %xmm0
	vdivsd	%xmm14, %xmm0, %xmm0
	vmovsd	%xmm0, %xmm13		/* alpha */

	/* x += alpha * p */
	movq	%r12, %rcx
	xorl	%eax, %eax
L_update_x:
	vmovsd	(%r9,%rax,8), %xmm0
	vmovsd	(%r14,%rax,8), %xmm1
	vmulsd	%xmm13, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r9,%rax,8)
	incq	%rax
	cmpq	%rcx, %rax
	jne	L_update_x

	/* r_new = r - alpha * Ap   (overwrite r) */
	movq	%r12, %rcx
	xorl	%eax, %eax
	leaq	0(,%r12,8), %rdx
	leaq	(%r15,%rdx,2), %rsi	/* Ap */
L_update_r:
	vmovsd	(%r15,%rax,8), %xmm0
	vmovsd	(%rsi,%rax,8), %xmm1
	vmulsd	%xmm13, %xmm1, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r15,%rax,8)
	incq	%rax
	cmpq	%rcx, %rax
	jne	L_update_r

	/* new_r^T new_r */
	movq	%r15, %rdi
	movq	%r15, %rsi
	movq	%r12, %rdx
	call	dot_product
	vmovsd	%xmm0, %xmm12

	/* beta = new_r^T new_r / old_r^T old_r */
	vmovsd	%xmm12, %xmm0
	vdivsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, %xmm11		/* beta */

	/* p = r_new + beta * p */
	movq	%r12, %rcx
	xorl	%eax, %eax
L_update_p:
	vmovsd	(%r15,%rax,8), %xmm0
	vmovsd	(%r14,%rax,8), %xmm1
	vmulsd	%xmm11, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r14,%rax,8)
	incq	%rax
	cmpq	%rcx, %rax
	jne	L_update_p

	/* update r^T r */
	vmovsd	%xmm12, %xmm15

	incq	%r11
	cmpq	%r10, %r11
	jb	L_loop

L_done:
	/* return r^T r in xmm0 */
	vmovsd	%xmm15, %xmm0

	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

/* Helper: dot_product(rdi=x, rsi=y, rdx=N) -> sum x*y in xmm0 */
dot_product:
	xorpd	%xmm0, %xmm0
	movq	%rdx, %rcx
	testq	%rcx, %rcx
	jz	L_dot_end
	xorl	%eax, %eax
L_dot_loop:
	vmovsd	(%rdi,%rax,8), %xmm1
	vmovsd	(%rsi,%rax,8), %xmm2
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rax
	cmpq	%rcx, %rax
	jne	L_dot_loop
L_dot_end:
	ret

/* Helper: apply_A(rdi=input, rsi=output)
   Computes A*input into output.
   Uses dimensions from rbx (nx), rbp (ny), r13 (nz), and N in r12.
   To avoid clobbering caller-saved, we'll save what we use on stack.
*/
apply_A:
	/* Save used regs */
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rdi
	pushq	%rsi

	/* rdi=input, rsi=output */
	movq	%rdi, %r14		/* input */
	movq	%rsi, %r15		/* output */

	/* Zero output */
	movq	%r12, %rcx
	xorl	%eax, %eax
L_zero_out:
	vmovsd	$0.0, (%r15,%rax,8)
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

	/* value = 6 * in[index] */
	movq	%rax, %rcx
	vmovsd	(%r14,%rcx,8), %xmm0
	vmulsd	$6.0, %xmm0, %xmm0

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
	vmovsd	(%r14,%rdx,8), %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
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
	vmovsd	(%r14,%rdx,8), %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
L_skip_right:

	/* down (j-1) */
	cmpq	$0, %r9
	je	L_skip_down
	movq	%r8, %rdx
	imulq	%rbp, %rdx
	decq	%rdx
	imulq	%r13, %rdx
	addq	%r10, %rdx
	vmovsd	(%r14,%rdx,8), %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
L_skip_down:

	/* up (j+1) */
	movq	%r8, %rdx
	imulq	%rbp, %rdx
	incq	%rdx
	cmpq	%rbp, %rdx
	jge	L_skip_up
	imulq	%r13, %rdx
	addq	%r10, %rdx
	vmovsd	(%r14,%rdx,8), %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
L_skip_up:

	/* back (k-1) */
	cmpq	$0, %r10
	je	L_skip_back
	movq	%r8, %rdx
	imulq	%rbp, %rdx
	addq	%r9, %rdx
	imulq	%r13, %rdx
	decq	%rdx
	vmovsd	(%r14,%rdx,8), %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
L_skip_back:

	/* front (k+1) */
	movq	%r8, %rdx
	imulq	%rbp, %rdx
	addq	%r9, %rdx
	imulq	%r13, %rdx
	incq	%rdx
	cmpq	%r13, %r10
	jge	L_skip_front
	/* need k+1 < nz; if k==nz-1 then skip */
	movq	%r10, %rax_temp
	incq	%rax_temp
	cmpq	%r13, %rax_temp
	jge	L_skip_front
	vmovsd	(%r14,%rdx,8), %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
L_skip_front:

	/* store to output */
	vmovsd	%xmm0, (%r15,%rcx,8)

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
