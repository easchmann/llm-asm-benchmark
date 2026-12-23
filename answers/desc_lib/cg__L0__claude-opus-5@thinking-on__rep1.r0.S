/* x86-64 System V, GNU as (AT&T syntax)
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * SSE2/AVX/AVX2 only (no AVX-512, no FMA, no external calls).
 *
 * Stack frame layout (offsets from %rbp):
 *   -8   nx
 *   -16  ny
 *   -24  nz
 *   -32  n          = nx*ny*nz
 *   -40  si_b       = ny*nz*8   (i-stride in bytes)
 *   -48  sj_b       = nz*8      (j-stride in bytes)
 *   -56  x
 *   -64  b
 *   -72  r          = work
 *   -80  p          = work + n
 *   -88  q          = work + 2n
 *   -96  iters (loop counter)
 *   -104 rr
 *   -112 alpha
 *   -120 beta
 *   -128 saved rbx
 *   -136 saved r12
 *   -144 saved r13
 *   -152 saved r14
 *   -160 saved r15
 *   -168 nx-1
 *   -176 ny-1
 *   -184 nz*8
 *   -192 vector limit = nz*8 - 40
 */

	.section .rodata
	.align	8
.LC6:
	.double	6.0

	.text
	.globl	cg
	.type	cg,@function
cg:
	pushq	%rbp
	movq	%rsp, %rbp
	subq	$192, %rsp
	movq	%rbx, -128(%rbp)
	movq	%r12, -136(%rbp)
	movq	%r13, -144(%rbp)
	movq	%r14, -152(%rbp)
	movq	%r15, -160(%rbp)

	movq	%rdi, -8(%rbp)		/* nx    */
	movq	%rsi, -16(%rbp)		/* ny    */
	movq	%rdx, -24(%rbp)		/* nz    */
	movq	%rcx, -96(%rbp)		/* iters */
	movq	%r8,  -64(%rbp)		/* b     */
	movq	%r9,  -56(%rbp)		/* x     */

	/* n = nx*ny*nz */
	movq	%rdi, %rax
	imulq	%rsi, %rax
	imulq	%rdx, %rax
	movq	%rax, -32(%rbp)

	/* strides in bytes */
	movq	%rsi, %rax
	imulq	%rdx, %rax
	shlq	$3, %rax
	movq	%rax, -40(%rbp)
	movq	%rdx, %rax
	shlq	$3, %rax
	movq	%rax, -48(%rbp)

	/* r = work, p = work+n, q = work+2n */
	movq	16(%rbp), %rax
	movq	%rax, -72(%rbp)
	movq	-32(%rbp), %rdx
	shlq	$3, %rdx		/* n*8 */
	addq	%rdx, %rax
	movq	%rax, -80(%rbp)
	addq	%rdx, %rax
	movq	%rax, -88(%rbp)

	/* apply(x, q) */
	movq	-56(%rbp), %rdi
	movq	-88(%rbp), %rsi
	call	.Lapply

	/* r[i] = b[i] - q[i];  p[i] = r[i] */
	movq	-64(%rbp), %rdi		/* b */
	movq	-88(%rbp), %rsi		/* q */
	movq	-72(%rbp), %rdx		/* r */
	movq	-80(%rbp), %rcx		/* p */
	movq	-32(%rbp), %r8
	shlq	$3, %r8
	leaq	-32(%r8), %r9
	xorq	%rax, %rax
.LA1:
	cmpq	%r9, %rax
	jg	.LA2
	vmovupd	(%rdi,%rax), %ymm0
	vsubpd	(%rsi,%rax), %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx,%rax)
	vmovupd	%ymm0, (%rcx,%rax)
	addq	$32, %rax
	jmp	.LA1
.LA2:
	cmpq	%r8, %rax
	jge	.LA3
	vmovsd	(%rdi,%rax), %xmm0
	vsubsd	(%rsi,%rax), %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx,%rax)
	vmovsd	%xmm0, (%rcx,%rax)
	addq	$8, %rax
	jmp	.LA2
.LA3:

	/* rr = dot(r,r) */
	movq	-72(%rbp), %rdi
	movq	-72(%rbp), %rsi
	call	.Ldot
	vmovsd	%xmm0, -104(%rbp)

/* ---------------- main iteration loop ---------------- */
.Lit_loop:
	cmpq	$0, -96(%rbp)
	jle	.Lfinish

	/* apply(p, q) */
	movq	-80(%rbp), %rdi
	movq	-88(%rbp), %rsi
	call	.Lapply

	/* alpha = rr / dot(p,q) */
	movq	-80(%rbp), %rdi
	movq	-88(%rbp), %rsi
	call	.Ldot
	vmovsd	-104(%rbp), %xmm1
	vdivsd	%xmm0, %xmm1, %xmm2
	vmovsd	%xmm2, -112(%rbp)

	/* x += alpha*p ; r -= alpha*q */
	vbroadcastsd	-112(%rbp), %ymm7
	movq	-56(%rbp), %rdi		/* x */
	movq	-80(%rbp), %rsi		/* p */
	movq	-72(%rbp), %rdx		/* r */
	movq	-88(%rbp), %rcx		/* q */
	movq	-32(%rbp), %r8
	shlq	$3, %r8
	leaq	-32(%r8), %r9
	xorq	%rax, %rax
.LB1:
	cmpq	%r9, %rax
	jg	.LB2
	vmovupd	(%rsi,%rax), %ymm0
	vmulpd	%ymm7, %ymm0, %ymm0
	vaddpd	(%rdi,%rax), %ymm0, %ymm0
	vmovupd	%ymm0, (%rdi,%rax)
	vmovupd	(%rcx,%rax), %ymm1
	vmulpd	%ymm7, %ymm1, %ymm1
	vmovupd	(%rdx,%rax), %ymm2
	vsubpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rdx,%rax)
	addq	$32, %rax
	jmp	.LB1
.LB2:
	cmpq	%r8, %rax
	jge	.LB3
	vmovsd	(%rsi,%rax), %xmm0
	vmulsd	%xmm7, %xmm0, %xmm0
	vaddsd	(%rdi,%rax), %xmm0, %xmm0
	vmovsd	%xmm0, (%rdi,%rax)
	vmovsd	(%rcx,%rax), %xmm1
	vmulsd	%xmm7, %xmm1, %xmm1
	vmovsd	(%rdx,%rax), %xmm2
	vsubsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx,%rax)
	addq	$8, %rax
	jmp	.LB2
.LB3:

	/* rr_new = dot(r,r) ; beta = rr_new/rr ; rr = rr_new */
	movq	-72(%rbp), %rdi
	movq	-72(%rbp), %rsi
	call	.Ldot
	vmovsd	-104(%rbp), %xmm1
	vdivsd	%xmm1, %xmm0, %xmm2
	vmovsd	%xmm2, -120(%rbp)
	vmovsd	%xmm0, -104(%rbp)

	/* p = r + beta*p */
	vbroadcastsd	-120(%rbp), %ymm7
	movq	-72(%rbp), %rdi		/* r */
	movq	-80(%rbp), %rsi		/* p */
	movq	-32(%rbp), %r8
	shlq	$3, %r8
	leaq	-32(%r8), %r9
	xorq	%rax, %rax
.LC1:
	cmpq	%r9, %rax
	jg	.LC2
	vmovupd	(%rsi,%rax), %ymm0
	vmulpd	%ymm7, %ymm0, %ymm0
	vaddpd	(%rdi,%rax), %ymm0, %ymm0
	vmovupd	%ymm0, (%rsi,%rax)
	addq	$32, %rax
	jmp	.LC1
.LC2:
	cmpq	%r8, %rax
	jge	.LC3
	vmovsd	(%rsi,%rax), %xmm0
	vmulsd	%xmm7, %xmm0, %xmm0
	vaddsd	(%rdi,%rax), %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi,%rax)
	addq	$8, %rax
	jmp	.LC2
.LC3:
	decq	-96(%rbp)
	jmp	.Lit_loop

.Lfinish:
	vmovsd	-104(%rbp), %xmm0
	movq	-128(%rbp), %rbx
	movq	-136(%rbp), %r12
	movq	-144(%rbp), %r13
	movq	-152(%rbp), %r14
	movq	-160(%rbp), %r15
	vzeroupper
	movq	%rbp, %rsp
	popq	%rbp
	ret

/* =====================================================================
 * .Lapply : v = A*u   (7-point Laplacian, Dirichlet-style boundaries)
 *   %rdi = u, %rsi = v ; sizes read from the frame.
 *   Clobbers rax,rcx,rdx,r8-r15,rbx, ymm0-ymm1, ymm9-ymm15.
 *
 * For each row (fixed i,j) the four "same-k" neighbour rows are read
 * through pointers that always address valid memory; non-existing
 * neighbours get an all-zero AND-mask so the subtraction is a no-op
 * (x - 0.0 == x bit-exactly).  The two k-neighbours are handled with
 * shifted loads, with k=0 and k=nz-1 peeled off as scalar work.
 * =====================================================================*/
.Lapply:
	vbroadcastsd	.LC6(%rip), %ymm11	/* 6.0        */
	vpcmpeqd	%ymm10, %ymm10, %ymm10	/* all ones   */
	vxorpd	%ymm9, %ymm9, %ymm9		/* all zeros  */

	movq	-8(%rbp), %rax
	decq	%rax
	movq	%rax, -168(%rbp)		/* nx-1 */
	movq	-16(%rbp), %rax
	decq	%rax
	movq	%rax, -176(%rbp)		/* ny-1 */
	movq	-24(%rbp), %rax
	shlq	$3, %rax
	movq	%rax, -184(%rbp)		/* nz*8 */
	subq	$40, %rax
	movq	%rax, -192(%rbp)		/* nz*8-40 */

	movq	%rdi, %r10			/* uc */
	movq	%rsi, %r11			/* vc */
	xorq	%r8, %r8			/* i  */
.Lap_i:
	cmpq	-8(%rbp), %r8
	jge	.Lap_done

	vmovapd	%ymm9, %ymm12
	testq	%r8, %r8
	jz	1f
	vmovapd	%ymm10, %ymm12			/* i>0 : up exists */
1:
	vmovapd	%ymm9, %ymm13
	cmpq	-168(%rbp), %r8
	jge	2f
	vmovapd	%ymm10, %ymm13			/* i<nx-1 : down exists */
2:
	xorq	%r9, %r9			/* j */
.Lap_j:
	cmpq	-16(%rbp), %r9
	jge	.Lap_inext

	vmovapd	%ymm9, %ymm14
	testq	%r9, %r9
	jz	3f
	vmovapd	%ymm10, %ymm14			/* j>0 */
3:
	vmovapd	%ymm9, %ymm15
	cmpq	-176(%rbp), %r9
	jge	4f
	vmovapd	%ymm10, %ymm15			/* j<ny-1 */
4:
	/* neighbour row pointers (safe addresses even when masked off) */
	movq	%r10, %rbx
	movq	%r10, %rax
	subq	-40(%rbp), %rax
	testq	%r8, %r8
	cmovne	%rax, %rbx			/* up    */

	movq	%r10, %r12
	movq	%r10, %rax
	addq	-40(%rbp), %rax
	cmpq	-168(%rbp), %r8
	cmovl	%rax, %r12			/* down  */

	movq	%r10, %r13
	movq	%r10, %rax
	subq	-48(%rbp), %rax
	testq	%r9, %r9
	cmovne	%rax, %r13			/* left  */

	movq	%r10, %r14
	movq	%r10, %rax
	addq	-48(%rbp), %rax
	cmpq	-176(%rbp), %r9
	cmovl	%rax, %r14			/* right */

	/* ---- k = 0 (scalar, no k-1 neighbour) ---- */
	vmovsd	(%r10), %xmm0
	vmulsd	%xmm11, %xmm0, %xmm0
	vmovsd	(%rbx), %xmm1
	vandpd	%xmm12, %xmm1, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%r12), %xmm1
	vandpd	%xmm13, %xmm1, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%r13), %xmm1
	vandpd	%xmm14, %xmm1, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%r14), %xmm1
	vandpd	%xmm15, %xmm1, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	cmpq	$1, -24(%rbp)
	jle	5f
	vmovsd	8(%r10), %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
5:
	vmovsd	%xmm0, (%r11)
	movq	$8, %r15			/* byte offset of k=1 */

	/* ---- interior vector loop: k=1 .. nz-2 in groups of 4 ---- */
	movq	-192(%rbp), %rax
	cmpq	%rax, %r15
	jg	.Lap_tail
.Lap_vec:
	vmovupd	(%r10,%r15), %ymm0
	vmulpd	%ymm11, %ymm0, %ymm0
	vmovupd	(%rbx,%r15), %ymm1
	vandpd	%ymm12, %ymm1, %ymm1
	vsubpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%r12,%r15), %ymm1
	vandpd	%ymm13, %ymm1, %ymm1
	vsubpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%r13,%r15), %ymm1
	vandpd	%ymm14, %ymm1, %ymm1
	vsubpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%r14,%r15), %ymm1
	vandpd	%ymm15, %ymm1, %ymm1
	vsubpd	%ymm1, %ymm0, %ymm0
	vmovupd	-8(%r10,%r15), %ymm1
	vsubpd	%ymm1, %ymm0, %ymm0
	vmovupd	8(%r10,%r15), %ymm1
	vsubpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r11,%r15)
	addq	$32, %r15
	cmpq	%rax, %r15
	jle	.Lap_vec

	/* ---- scalar tail: remaining k (k>=1 guaranteed) ---- */
.Lap_tail:
	movq	-184(%rbp), %rdx		/* nz*8 */
	cmpq	%rdx, %r15
	jge	.Lap_rowdone
.Lap_tbody:
	vmovsd	(%r10,%r15), %xmm0
	vmulsd	%xmm11, %xmm0, %xmm0
	vmovsd	(%rbx,%r15), %xmm1
	vandpd	%xmm12, %xmm1, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%r12,%r15), %xmm1
	vandpd	%xmm13, %xmm1, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%r13,%r15), %xmm1
	vandpd	%xmm14, %xmm1, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%r14,%r15), %xmm1
	vandpd	%xmm15, %xmm1, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	-8(%r10,%r15), %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	leaq	-8(%rdx), %rax
	cmpq	%rax, %r15
	jge	6f
	vmovsd	8(%r10,%r15), %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
6:
	vmovsd	%xmm0, (%r11,%r15)
	addq	$8, %r15
	cmpq	%rdx, %r15
	jl	.Lap_tbody

.Lap_rowdone:
	addq	-48(%rbp), %r10
	addq	-48(%rbp), %r11
	incq	%r9
	jmp	.Lap_j
.Lap_inext:
	incq	%r8
	jmp	.Lap_i
.Lap_done:
	ret

/* =====================================================================
 * .Ldot : returns sum a[i]*b[i] in %xmm0
 *   %rdi = a, %rsi = b, n read from frame.
 *   Clobbers rax, rdx, r8, ymm0-ymm7.
 * =====================================================================*/
.Ldot:
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	movq	-32(%rbp), %rdx
	shlq	$3, %rdx			/* n*8 bytes */
	xorq	%rax, %rax
	leaq	-128(%rdx), %r8
	cmpq	%r8, %rax
	jg	.Ld_rem
.Ld_big:
	vmovupd	(%rdi,%rax), %ymm4
	vmulpd	(%rsi,%rax), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	vmovupd	32(%rdi,%rax), %ymm5
	vmulpd	32(%rsi,%rax), %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1
	vmovupd	64(%rdi,%rax), %ymm6
	vmulpd	64(%rsi,%rax), %ymm6, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2
	vmovupd	96(%rdi,%rax), %ymm7
	vmulpd	96(%rsi,%rax), %ymm7, %ymm7
	vaddpd	%ymm7, %ymm3, %ymm3
	addq	$128, %rax
	cmpq	%r8, %rax
	jle	.Ld_big
.Ld_rem:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	leaq	-32(%rdx), %r8
	cmpq	%r8, %rax
	jg	.Ld_hsum
.Ld_four:
	vmovupd	(%rdi,%rax), %ymm4
	vmulpd	(%rsi,%rax), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$32, %rax
	cmpq	%r8, %rax
	jle	.Ld_four
.Ld_hsum:
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
.Ld_tail:
	cmpq	%rdx, %rax
	jge	.Ld_end
	vmovsd	(%rdi,%rax), %xmm1
	vmulsd	(%rsi,%rax), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %rax
	jmp	.Ld_tail
.Ld_end:
	ret

	.size	cg, .-cg
	.section	.note.GNU-stack,"",@progbits
