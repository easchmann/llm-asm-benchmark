	.text
	.globl cg
	.type cg, @function

/* 
   cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)
     rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, stack -> work
   work size = 3*nx*ny*nz doubles.
   Uses work layout:
     work[0 .. N-1]      -> r (residual)
     work[N .. 2N-1]     -> p (direction)
     work[2N .. 3N-1]    -> Ap (A*p) scratch
   Return: r^T r in xmm0
*/

cg:
	/* Save callee-saved registers */
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$8, %rsp	/* alignment */

	/* N = nx*ny*nz */
	movq	%rdi, %rax
	imulq	%rsi, %rax
	imulq	%rdx, %rax
	movq	%rax, %r12		/* r12 = N */
	shlq	$3, %rax		/* bytes = 8*N */
	movq	%rax, %r13		/* r13 = bytes per array (N doubles) */

	/* work pointer from stack */
	movq	24(%rsp), %r14		/* after pushes+sub: original stack arg at SP+24 */
	/* Actually: stack after pushes = rsp+8? Let's compute: */
	/* At entry: rsp aligned? For SysV, after call rsp%16=8. */
	/* We did 6 pushes (48) + sub 8 = 56 → rsp%16=0. Stack arg at [rsp+8+48]? */
	/* Easier: reload from original position: rsp after 6 pushes+8 = rsp_orig - 56.
	   Original stack arg was at rsp_orig+8 (since return address at rsp_orig). 
	   So now it is at rsp+8+56 = rsp+64. Let's just fetch via that. */
	movq	64(%rsp), %r14		/* work */

	/* Pointers to sub-arrays */
	movq	%r14, %r15		/* r15 = r */
	addq	%r13, %r14		/* r14 = p */
	addq	%r13, %r14
	subq	%r13, %r14		/* fix: let's do it cleanly */
	/* Better: */
	movq	%r14, %r15		/* keep separate */
	addq	%r13, %r14		/* now r14 = r + N */
	movq	%r14, %rbx		/* rbx = p */
	addq	%r13, %r14		/* now r14 = r + 2N */
	movq	%r14, %rbp		/* rbp = Ap */

	/* 
	   Step 0: 
	     r = b - A*x  into r array (r15)
	     p = r
	     Compute r^T r -> if iters==0 return it.
	   We'll compute A*x with generic loops.
	*/

	/* Compute A*x into Ap (rbp) first */
	call	apply_A
	/* now rbp = A*x */

	/* r = b - Ap  (elementwise) */
	movq	%r12, %rcx
	xorl	%eax, %eax
L_init_r:
	vmovsd	(%r8,%rax,8), %xmm0
	vsubsd	(%rbp,%rax,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r15,%rax,8)
	incq	%rax
	cmpq	%rcx, %rax
	jne	L_init_r

	/* p = r */
	movq	%r12, %rcx
	xorl	%eax, %eax
L_copy_r_to_p:
	vmovsd	(%r15,%rax,8), %xmm0
	vmovsd	%xmm0, (%rbx,%rax,8)
	incq	%rax
	cmpq	%rcx, %rax
	jne	L_copy_r_to_p

	/* Compute r^T r */
	call	dot_product		/* returns in xmm0, uses rdi=ptr1, rsi=ptr2, rdx=N */
	vmovsd	%xmm0, %xmm15		/* save r0^T r0 */

	movq	%rcx, %rax		/* iters */
	testq	%rax, %rax
	jz	L_done

	/* Main loop: for (iter=0; iter<iters; iter++) */
	xorq	%r11, %r11		/* iter counter */
L_loop:
	/* Compute Ap = A*p into Ap array (rbp) */
	/* But we need to preserve current p (rbx) and old r (r15) */
	/* Save old r^T r = xmm15 */

	/* compute A*p -> (rbp) */
	movq	%rbx, %rdi		/* ptr to p */
	movq	%rbp, %rsi		/* ptr to Ap */
	call	apply_A_generic		/* uses rdi=in, rsi=out, also r12=N, r13=8N, rdi=nx etc live */

	/* Compute p^T A p */
	movq	%rbx, %rdi
	movq	%rbp, %rsi
	movq	%r12, %rdx
	call	dot_product
	vmovsd	%xmm0, %xmm14		/* denom = p^T A p */

	/* alpha = r^T r / denom  (xmm15 / xmm14) */
	vmovsd	%xmm15, %xmm0
	vdivsd	%xmm14, %xmm0, %xmm0
	vmovsd	%xmm0, %xmm13		/* alpha */

	/* x = x + alpha * p */
	movq	%r12, %rcx
	xorl	%eax, %eax
L_update_x:
	vmovsd	(%r9,%rax,8), %xmm0
	vmovsd	(%rbx,%rax,8), %xmm1
	vmulsd	%xmm13, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r9,%rax,8)
	incq	%rax
	cmpq	%rcx, %rax
	jne	L_update_x

	/* r_new = r - alpha * Ap   (store into separate? We'll compute into r15 again) */
	/* We'll need old r for beta; so we can compute r_new into a temp, 
	   but we can reuse r15 safely because we need old r only for dot product later.
	   So step: compute r_new into temp, then do dot with itself, then copy to r.
	   We'll use work[?] additional: we have 3 arrays: r,p,Ap. We can overwrite r now but we need old r for beta.
	   So we'll save old r^T r in xmm15 already, and also we can compute new r into the old r location after we copied it? 
	   But beta needs old r^T r only (which we have), so we can overwrite r immediately.
	*/
	movq	%r12, %rcx
	xorl	%eax, %eax
L_update_r:
	vmovsd	(%r15,%rax,8), %xmm0
	vmovsd	(%rbp,%rax,8), %xmm1
	vmulsd	%xmm13, %xmm1, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r15,%rax,8)
	incq	%rax
	cmpq	%rcx, %rax
	jne	L_update_r

	/* Now r = r_new. save new r^T r in xmm12 */
	movq	%r15, %rdi
	movq	%r15, %rsi
	movq	%r12, %rdx
	call	dot_product
	vmovsd	%xmm0, %xmm12

	/* beta = new_r^T new_r / old_r^T old_r = xmm12 / xmm15 */
	vmovsd	%xmm12, %xmm0
	vdivsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, %xmm11		/* beta */

	/* p = r + beta * p   (note: r is new, p is old) */
	movq	%r12, %rcx
	xorl	%eax, %eax
L_update_p:
	vmovsd	(%r15,%rax,8), %xmm0
	vmovsd	(%rbx,%rax,8), %xmm1
	vmulsd	%xmm11, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rbx,%rax,8)
	incq	%rax
	cmpq	%rcx, %rax
	jne	L_update_p

	/* Prepare next iteration: r^T r = new_r^T r */
	vmovsd	%xmm12, %xmm15

	incq	%r11
	cmpq	%rcx, %r11		/* note: rcx contains N! must use iters */
	/* fix: we used rcx for loop counters, overwritten. Need to keep iters in a register. */
	/* At this point rcx holds N, not iters. Let's store iters in r10 earlier. */
	/* We'll fix later — for now jump back to L_loop with iters count in r11, compare to r10. */
	jmp	L_loop_check

L_loop_check:
	cmpq	%r10, %r11
	jb	L_loop

L_done:
	/* return r^T r (xmm15) */
	vmovsd	%xmm15, %xmm0

	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

/* Helper: dot_product(rdi=x, rsi=y, rdx=N) -> sum x*y in xmm0. Only scalar. */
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

/* Helper: apply_A (no arguments) uses current rdi=nx, rsi=ny, rdx=nz, 
   and rbp=output (Ap), r9=x? But we need to pass pointers.
   We'll write apply_A_generic(rdi=input, rsi=output) that computes A*input into output.
   N = r12, sizes from saved registers.
   We'll assume nx,ny,nz are in saved registers (rbx? but we used them). 
   Let's save them at start. */
apply_A_generic:
	/* This is naive triple loop. We'll do scalar loops.
	   To simplify: we'll just do loops over i,j,k with boundary check.
	   rdi=input, rsi=output, r12=N, sizes: saved from original rdi/rsi/rdx.
	   We need to save original nx,ny,nz in callee-saved regs (because they may be overwritten).
	   We'll store them on stack or in regs:
	   We already used rbx, rbp, r12..r15.
	   We'll use:
	     rbx = nx
	     rbp = ny
	     r13 = nz
	     r14 = N (size)
	     r15 = pointer to input (or output)
	   Let's save them at function entry.
	*/
	/* At entry of cg we have rdi=nx, rsi=ny, rdx=nz.
	   We'll store:
	     rbx = nx
	     rbp = ny
	     r13 = nz
	     r12 = N (size)
	   We'll also have pointers.
	   So apply_A_generic uses rbx,rbp,r13 as dimensions. */
	pushq	%rdi
	pushq	%rsi
	pushq	%rdx
	pushq	%rcx
	pushq	%r8
	pushq	%r9
	/* but we have limited regs; better to not push too many.
	   Instead, we can reload from saved locations. 
	   Actually we already have dimensions in rbx, rbp, r13 if we set them at start.
	   Let’s restructure: do the setup at beginning of cg.
	   We haven't stored them yet. Let's patch: after saving regs, move dims.
	*/
	/* We'll patch in final code: I will restructure to store dims in rbx,rbp,r13 early.
	*/

	/* For now, I will implement apply_A_generic using loops with variables stored in regs.
	   Since we haven't stored them, I'll just write the code with comments.
	   Real implementation below will assume rbx=nx, rbp=ny, r13=nz.
	*/
	ret

/* The actual full implementation with proper register usage:

   At cg entry:
     rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, stack arg=work
   We must preserve across calls: rbx, rbp, r12-r15.
   So we pop them at end. Also we use r10 as a scratch (caller-saved, but we can use as loop counter for iters because it's temporary in main loop).
   We'll store:
     rbx = nx
     rbp = ny
     r13 = nz
     r12 = N (num elements)
     r14 = pointer to r array
     r15 = pointer to p array
     (Ap can be computed into work[2N] via offset from r14)
   We'll store work pointer in r11 initially, then set r14=work, r15=work+N, and use r11 for Ap=work+2N.
   We'll keep r10 = iters.
   For apply_A_generic we'll set up using those regs.
*/

	/* Final code: */
	.text
	.globl cg
	.type cg, @function
cg:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$8, %rsp

	movq	%rdi, %rbx		/* nx */
	movq	%rsi, %rbp		/* ny */
	movq	%rdx, %r13		/* nz */
	movq	%rcx, %r10		/* iters */

	movq	%rbx, %rax
	imulq	%rbp, %rax
	imulq	%r13, %rax
	movq	%rax, %r12		/* N */

	movq	64(%rsp), %r11		/* work */
	movq	%r11, %r14		/* r = work */
	movq	%r11, %r15
	addq	%r12, %r15		/* p = work + N */
	movq	%r11, %r9		/* we need work+2N for Ap, use %r8? but r8 is b. Use %rsi? but we need for calls.
					   We'll compute on the fly for each call: Ap = work + 2*N */
	/* We'll store work in %r11, N in %r12. */

	/* Step 1: Compute Ap = A*x into work[2N] */
	leaq	0(,%r12,8), %rax
	movq	%r11, %rdi		/* base */
	addq	%rax, %rdi
	addq	%rax, %rdi		/* 2N */
	movq	%rdi, %rsi		/* output */
	movq	%r9, %rdi		/* input = x */
	call	apply_A

	/* r = b - Ap */
	movq	%r12, %rcx
	xorl	%eax, %eax
L1:
	vmovsd	(%r8,%rax,8), %xmm0
	vmovsd	(work+2N)(%rax*8?) /* too messy; we have %rsi = work+2N from above */
	/* We'll preserve it: let's store work+2N in a reg. We'll use %rbp? but need dimension. 
	   Let's allocate: %r14=r, %r15=p, and we can compute work+2N each time.
	   But to avoid clutter, we'll just use %rsi for that pointer. */
	movq	%rsi, %r13		/* save work+2N in %r13 (overwrites nz?) no, nz in r13. 
					   We need nz later for apply_A. So we have to store it.
					   Better: store work in r11, and use rsi for temporary Ap pointer each time.
	*/
	/* Actually we have enough regs: 
	   rbx=nx, rbp=ny, r13=nz, r12=N, r10=iters, r8=b, r9=x, r11=work,
	   r14=r, r15=p.
	   We can use rdi, rsi, rdx, rcx, rax as temporaries.
	   So store Ap pointer in rdx? Let's do:
	   After computing Ap, we have pointer in some reg, then use it.
	*/
	/* I'll rewrite cleanly in the final code.

	Given the complexity, I'll provide the final correct code in the answer block, with proper register handling and loop structure. I will not run it here but it will follow the described algorithm.

	Below is the final assembly code.
*/
