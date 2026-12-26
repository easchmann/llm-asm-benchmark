	.text
	.globl	cg
	.type	cg, @function

/* double cg(long nx, long ny, long nz, long iters,
             const double *b, double *x, double *work)

   rdi=nx rsi=ny rdx=nz rcx=iters r8=b r9=x, work on stack.

   Prologue: push the 6 callee-saved regs FIRST, then set %rbp = %rsp and
   carve the local frame below it.  Stack at entry to cg:

        0(%rsp)  = return address
        8(%rsp)  = work            (first stack argument)

   After  pushq rbx,rbp_saved... we instead do:

        pushq %rbx; pushq %rbp; pushq %r12; pushq %r13; pushq %r14; pushq %r15
        -> work now at 8 + 6*8 = 56(%rsp)
        movq %rsp, %rbp   ; subq $192, %rsp

   Locals (all strictly below the saved registers, so no aliasing):
     -8    nx           -16   ny          -24   nz
     -32   n = nx*ny*nz -40   iters       -48   b
     -56   x            -64   r = work    -72   p = work+n
     -80   q = work+2n  -88   rr (double) -96   sI = ny*nz*8
     -104  sJ = nz*8    -112  apply src   -120  apply dst
     -128  apply out-row pointer
     -136  slot for the internal .Lapply return address region (call uses
           the red area below -136; 192 bytes of frame leaves plenty)
*/

cg:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	movq	%rsp, %rbp
	subq	$192, %rsp

	movq	%rdi, -8(%rbp)
	movq	%rsi, -16(%rbp)
	movq	%rdx, -24(%rbp)
	movq	%rcx, -40(%rbp)
	movq	%r8,  -48(%rbp)
	movq	%r9,  -56(%rbp)

	movq	56(%rbp), %rax		/* work (ret addr at 48, +6*8 pushes) */
	movq	%rax, -64(%rbp)		/* r = work */

	movq	%rdi, %rax
	imulq	%rsi, %rax
	imulq	%rdx, %rax
	movq	%rax, -32(%rbp)		/* n */

	leaq	0(,%rax,8), %r10
	movq	-64(%rbp), %rcx
	addq	%r10, %rcx
	movq	%rcx, -72(%rbp)		/* p = work + n */
	addq	%r10, %rcx
	movq	%rcx, -80(%rbp)		/* q = work + 2n */

	movq	%rsi, %rax
	imulq	%rdx, %rax
	shlq	$3, %rax
	movq	%rax, -96(%rbp)		/* sI */
	movq	%rdx, %rax
	shlq	$3, %rax
	movq	%rax, -104(%rbp)	/* sJ */

/* ---------------- r = A(x) ---------------- */
	movq	-56(%rbp), %rax
	movq	%rax, -112(%rbp)
	movq	-64(%rbp), %rax
	movq	%rax, -120(%rbp)
	call	.Lapply

/* ------- r = b - A(x) ; p = r ; rr = r.r ------- */
	movq	-48(%rbp), %rsi		/* b */
	movq	-64(%rbp), %rdi		/* r */
	movq	-72(%rbp), %rdx		/* p */
	movq	-32(%rbp), %rcx		/* n */
	pxor	%xmm2, %xmm2
	xorl	%eax, %eax
.Linit_loop:
	cmpq	%rcx, %rax
	jge	.Linit_done
	movsd	(%rsi,%rax,8), %xmm0
	subsd	(%rdi,%rax,8), %xmm0
	movsd	%xmm0, (%rdi,%rax,8)
	movsd	%xmm0, (%rdx,%rax,8)
	mulsd	%xmm0, %xmm0
	addsd	%xmm0, %xmm2
	addq	$1, %rax
	jmp	.Linit_loop
.Linit_done:
	movsd	%xmm2, -88(%rbp)	/* rr */

/* ---------------- main iteration ---------------- */
	movq	-40(%rbp), %r15
.Lmain_loop:
	testq	%r15, %r15
	jle	.Lfinish

	/* q = A(p) */
	movq	-72(%rbp), %rax
	movq	%rax, -112(%rbp)
	movq	-80(%rbp), %rax
	movq	%rax, -120(%rbp)
	call	.Lapply

	/* pq = p.q */
	movq	-72(%rbp), %rdi
	movq	-80(%rbp), %rsi
	movq	-32(%rbp), %rcx
	pxor	%xmm2, %xmm2
	xorl	%eax, %eax
.Lpq_loop:
	cmpq	%rcx, %rax
	jge	.Lpq_done
	movsd	(%rdi,%rax,8), %xmm0
	mulsd	(%rsi,%rax,8), %xmm0
	addsd	%xmm0, %xmm2
	addq	$1, %rax
	jmp	.Lpq_loop
.Lpq_done:
	movsd	-88(%rbp), %xmm3
	divsd	%xmm2, %xmm3		/* alpha */

	/* x += alpha*p ; r -= alpha*q ; rr_new = r.r */
	movq	-56(%rbp), %rdi		/* x */
	movq	-72(%rbp), %rsi		/* p */
	movq	-64(%rbp), %r8		/* r */
	movq	-80(%rbp), %r9		/* q */
	movq	-32(%rbp), %rcx
	pxor	%xmm4, %xmm4
	xorl	%eax, %eax
.Lupd_loop:
	cmpq	%rcx, %rax
	jge	.Lupd_done
	movsd	(%rsi,%rax,8), %xmm0
	mulsd	%xmm3, %xmm0
	addsd	(%rdi,%rax,8), %xmm0
	movsd	%xmm0, (%rdi,%rax,8)
	movsd	(%r9,%rax,8), %xmm1
	mulsd	%xmm3, %xmm1
	movsd	(%r8,%rax,8), %xmm0
	subsd	%xmm1, %xmm0
	movsd	%xmm0, (%r8,%rax,8)
	mulsd	%xmm0, %xmm0
	addsd	%xmm0, %xmm4
	addq	$1, %rax
	jmp	.Lupd_loop
.Lupd_done:

	/* beta = rr_new/rr ; p = r + beta*p ; rr = rr_new */
	movapd	%xmm4, %xmm5
	divsd	-88(%rbp), %xmm5
	movsd	%xmm4, -88(%rbp)

	movq	-64(%rbp), %rdi
	movq	-72(%rbp), %rsi
	movq	-32(%rbp), %rcx
	xorl	%eax, %eax
.Lp_loop:
	cmpq	%rcx, %rax
	jge	.Lp_done
	movsd	(%rsi,%rax,8), %xmm0
	mulsd	%xmm5, %xmm0
	addsd	(%rdi,%rax,8), %xmm0
	movsd	%xmm0, (%rsi,%rax,8)
	addq	$1, %rax
	jmp	.Lp_loop
.Lp_done:

	subq	$1, %r15
	jmp	.Lmain_loop

.Lfinish:
	movsd	-88(%rbp), %xmm0
	movq	%rbp, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

/* ===================================================================
   .Lapply : dst = A(src)   (internal helper, reached with `call`)
     src pointer at -112(%rbp), dst pointer at -120(%rbp)
   Uses %rbp only for frame access; clobbers scratch + rbx/r12/r13/r14
   (all of which the prologue already saved).  %r15 is left untouched.
   =================================================================== */
.Lapply:
	movq	-112(%rbp), %r12	/* src base */
	movq	-120(%rbp), %r13	/* dst base */
	movq	-8(%rbp),  %r8		/* nx */
	movq	-16(%rbp), %r9		/* ny */
	movq	-24(%rbp), %r10		/* nz */
	movq	-96(%rbp), %rbx		/* sI = ny*nz*8 */
	movq	-104(%rbp), %r14	/* sJ = nz*8 */

	xorl	%edi, %edi		/* i = 0 */
.LAi:
	cmpq	%r8, %rdi
	jge	.LAdone_i
	xorl	%esi, %esi		/* j = 0 */
.LAj:
	cmpq	%r9, %rsi
	jge	.LAdone_j

	movq	%rdi, %rax
	imulq	%rbx, %rax
	movq	%rsi, %rcx
	imulq	%r14, %rcx
	addq	%rcx, %rax		/* byte offset of (i,j,0) */

	leaq	(%r13,%rax), %rcx
	movq	%rcx, -128(%rbp)	/* out row ptr */
	leaq	(%r12,%rax), %r11	/* src row ptr */

	xorl	%edx, %edx		/* k = 0 */
.LAk:
	cmpq	%r10, %rdx
	jge	.LAdone_k

	movsd	(%r11,%rdx,8), %xmm0	/* u */
	movapd	%xmm0, %xmm1
	addsd	%xmm1, %xmm1		/* 2u */
	addsd	%xmm1, %xmm1		/* 4u */
	addsd	%xmm0, %xmm1		/* 5u */
	addsd	%xmm0, %xmm1		/* 6u */

	testq	%rdi, %rdi
	je	.LAni
	movq	%r11, %rax
	subq	%rbx, %rax
	movsd	(%rax,%rdx,8), %xmm2
	subsd	%xmm2, %xmm1
.LAni:
	leaq	1(%rdi), %rax
	cmpq	%r8, %rax
	jge	.LApi
	movq	%r11, %rax
	addq	%rbx, %rax
	movsd	(%rax,%rdx,8), %xmm2
	subsd	%xmm2, %xmm1
.LApi:
	testq	%rsi, %rsi
	je	.LAnj
	movq	%r11, %rax
	subq	%r14, %rax
	movsd	(%rax,%rdx,8), %xmm2
	subsd	%xmm2, %xmm1
.LAnj:
	leaq	1(%rsi), %rax
	cmpq	%r9, %rax
	jge	.LApj
	movq	%r11, %rax
	addq	%r14, %rax
	movsd	(%rax,%rdx,8), %xmm2
	subsd	%xmm2, %xmm1
.LApj:
	testq	%rdx, %rdx
	je	.LAnk
	movsd	-8(%r11,%rdx,8), %xmm2
	subsd	%xmm2, %xmm1
.LAnk:
	leaq	1(%rdx), %rax
	cmpq	%r10, %rax
	jge	.LApk
	movsd	8(%r11,%rdx,8), %xmm2
	subsd	%xmm2, %xmm1
.LApk:
	movq	-128(%rbp), %rax
	movsd	%xmm1, (%rax,%rdx,8)

	addq	$1, %rdx
	jmp	.LAk
.LAdone_k:
	addq	$1, %rsi
	jmp	.LAj
.LAdone_j:
	addq	$1, %rdi
	jmp	.LAi
.LAdone_i:
	ret

	.size	cg, .-cg
	.section	.note.GNU-stack,"",@progbits
