/* spark_faceflux: WENO-Z reconstruction + HLLC/HLL Riemann solver
 * x86-64 System V, SSE2.  call-id 522538
 *
 * void spark_faceflux(long n, const double *q, const long *shock,
 *                     long hybrid, double tiny, double smalldens,
 *                     double smallpres, double cvisc, double *flux)
 *
 *  rdi = n, rsi = q, rdx = shock, rcx = hybrid
 *  xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
 *  flux on the stack.
 */

	.text
	.globl	spark_faceflux
	.type	spark_faceflux, @function

/* ---- stack frame layout (relative to %rsp after prologue) ---- */
	.set	QM,     0		/* qm[7]    */
	.set	QP,     56		/* qp[7]    */
	.set	PREVP,  112		/* prevp[7] */
	.set	UL_,    168		/* UL[5]    */
	.set	UR_,    208		/* UR[5]    */
	.set	FL_,    248		/* FL[5]    */
	.set	FR_,    288		/* FR[5]    */
	.set	US_,    328		/* US[5]    */
	.set	TINY,   368
	.set	SDENS,  376
	.set	SPRES,  384
	.set	CVISC,  392
	.set	FSAVE,  400		/* flattening result */
	.set	FPTR,   408		/* &flux[5*c]        */
	.set	HLLF,   416		/* hll flag          */
	.set	FRAME,  432

/* offsets inside a cell's 7 doubles */
	.set	oDENS, 0
	.set	oVELX, 8
	.set	oVELY, 16
	.set	oVELZ, 24
	.set	oPRES, 32
	.set	oGAMC, 40
	.set	oRHOE, 48
	.set	CELL,  56		/* bytes per cell */

/* extra displacement needed inside the local riemann subroutine,
   because `call` pushed a return address */
	.set	S8,    8

spark_faceflux:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$FRAME, %rsp

	/* flux: was at 8(%rsp) on entry; we pushed 48 bytes + FRAME */
	movq	FRAME+48+8(%rsp), %r14

	movq	%rdi, %r12			/* n          */
	leaq	224(%rsi), %rbx			/* &Q(0,0)    */
	movq	%rdx, %r13			/* shock      */
	movq	%rcx, %r15			/* hybrid     */
	movsd	%xmm0, TINY(%rsp)
	movsd	%xmm1, SDENS(%rsp)
	movsd	%xmm2, SPRES(%rsp)
	movsd	%xmm3, CVISC(%rsp)

	movq	$-1, %rbp			/* c = -1 */

/* =================== main loop over c = -1 .. n =================== */
.Lcloop:
	imulq	$CELL, %rbp, %rax
	addq	%rbx, %rax
	movq	%rax, %r10			/* r10 = &Q(c,0) */

/* ----------------------- flattening(q, c) ----------------------- */
	movsd	.LC_one(%rip), %xmm15		/* m = 1.0 */
	movq	%r10, %r11
	subq	$CELL, %r11			/* ii = c-1 */
	movl	$3, %r9d
.Lflat_loop:
	/* dp  = Q(ii+1,PRES) - Q(ii-1,PRES) */
	movsd	CELL+oPRES(%r11), %xmm0
	subsd	-CELL+oPRES(%r11), %xmm0
	/* dp2 = Q(ii+2,PRES) - Q(ii-2,PRES) */
	movsd	2*CELL+oPRES(%r11), %xmm1
	subsd	-2*CELL+oPRES(%r11), %xmm1
	andpd	.LC_absmask(%rip), %xmm0	/* ad  */
	andpd	.LC_absmask(%rip), %xmm1	/* ad2 */
	maxsd	.LC_1em99(%rip), %xmm1		/* ad2 > 1e-99 ? ad2 : 1e-99 */
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2			/* beta */
	/* z = ad / (gamc * pres) */
	movsd	oGAMC(%r11), %xmm3
	mulsd	oPRES(%r11), %xmm3
	divsd	%xmm3, %xmm0			/* z */
	/* f = clamp((0.85 - beta)/(0.85-0.75), 0, 1) */
	movsd	.LC_085(%rip), %xmm4
	subsd	%xmm2, %xmm4
	divsd	.LC_d010(%rip), %xmm4
	minsd	.LC_one(%rip), %xmm4
	xorpd	%xmm5, %xmm5
	maxsd	%xmm5, %xmm4
	/* converging? Q(ii+1,VELX) < Q(ii-1,VELX) */
	movsd	CELL+oVELX(%r11), %xmm6
	comisd	-CELL+oVELX(%r11), %xmm6
	jae	.Lflat_noconv
	movsd	.LC_075(%rip), %xmm7
	subsd	%xmm0, %xmm7
	divsd	.LC_d050(%rip), %xmm7
	minsd	.LC_one(%rip), %xmm7
	maxsd	%xmm7, %xmm4
	jmp	.Lflat_have
.Lflat_noconv:
	movsd	.LC_one(%rip), %xmm4
.Lflat_have:
	minsd	%xmm4, %xmm15
	addq	$CELL, %r11
	decl	%r9d
	jnz	.Lflat_loop

	movsd	%xmm15, FSAVE(%rsp)

/* --------------- reconstruct(q, c, f, ...) -> qm, qp --------------- */
	xorl	%r9d, %r9d			/* v = 0 */
.Lrec_loop:
	movsd	-2*CELL(%r10), %xmm8		/* s0 */
	movsd	-CELL(%r10), %xmm9		/* s1 */
	movsd	(%r10), %xmm10			/* s2 */
	movsd	CELL(%r10), %xmm11		/* s3 */
	movsd	2*CELL(%r10), %xmm12		/* s4 */

	/* ---- b1 : t = s0-2s1+s2 ; u = s0-4s1+3s2 ---- */
	movapd	%xmm9, %xmm0
	addsd	%xmm0, %xmm0			/* 2 s1 */
	movapd	%xmm8, %xmm1
	subsd	%xmm0, %xmm1
	addsd	%xmm10, %xmm1			/* t */
	mulsd	%xmm1, %xmm1
	mulsd	.LC_1312(%rip), %xmm1
	movapd	%xmm9, %xmm2
	mulsd	.LC_four(%rip), %xmm2
	movapd	%xmm8, %xmm3
	subsd	%xmm2, %xmm3
	movapd	%xmm10, %xmm2
	mulsd	.LC_three(%rip), %xmm2
	addsd	%xmm2, %xmm3			/* u */
	mulsd	%xmm3, %xmm3
	mulsd	.LC_025(%rip), %xmm3
	addsd	%xmm3, %xmm1			/* b1 -> xmm1 */

	/* ---- b2 : t = s1-2s2+s3 ; u = s1-s3 ---- */
	movapd	%xmm10, %xmm0
	addsd	%xmm0, %xmm0
	movapd	%xmm9, %xmm2
	subsd	%xmm0, %xmm2
	addsd	%xmm11, %xmm2
	mulsd	%xmm2, %xmm2
	mulsd	.LC_1312(%rip), %xmm2
	movapd	%xmm9, %xmm3
	subsd	%xmm11, %xmm3
	mulsd	%xmm3, %xmm3
	mulsd	.LC_025(%rip), %xmm3
	addsd	%xmm3, %xmm2			/* b2 -> xmm2 */

	/* ---- b3 : t = s2-2s3+s4 ; u = 3s2-4s3+s4 ---- */
	movapd	%xmm11, %xmm0
	addsd	%xmm0, %xmm0
	movapd	%xmm10, %xmm4
	subsd	%xmm0, %xmm4
	addsd	%xmm12, %xmm4
	mulsd	%xmm4, %xmm4
	mulsd	.LC_1312(%rip), %xmm4
	movapd	%xmm10, %xmm5
	mulsd	.LC_three(%rip), %xmm5
	movapd	%xmm11, %xmm0
	mulsd	.LC_four(%rip), %xmm0
	subsd	%xmm0, %xmm5
	addsd	%xmm12, %xmm5			/* u */
	mulsd	%xmm5, %xmm5
	mulsd	.LC_025(%rip), %xmm5
	addsd	%xmm5, %xmm4			/* b3 -> xmm4 */

	/* tau = |b1 - b3| */
	movapd	%xmm1, %xmm0
	subsd	%xmm4, %xmm0
	andpd	.LC_absmask(%rip), %xmm0	/* tau */

	/* b_k' = 1 + tau/(b_k + 1e-36) */
	addsd	.LC_1em36(%rip), %xmm1
	movapd	%xmm0, %xmm3
	divsd	%xmm1, %xmm3
	addsd	.LC_one(%rip), %xmm3		/* B1 -> xmm3 */

	addsd	.LC_1em36(%rip), %xmm2
	movapd	%xmm0, %xmm5
	divsd	%xmm2, %xmm5
	addsd	.LC_one(%rip), %xmm5		/* B2 -> xmm5 */

	addsd	.LC_1em36(%rip), %xmm4
	movapd	%xmm0, %xmm6
	divsd	%xmm4, %xmm6
	addsd	.LC_one(%rip), %xmm6		/* B3 -> xmm6 */

	/* ================= up side ================= */
	/* P1 = 2/6 s0 - 7/6 s1 + 11/6 s2 */
	movapd	%xmm8, %xmm13
	mulsd	.LC_2_6(%rip), %xmm13
	movapd	%xmm9, %xmm0
	mulsd	.LC_m7_6(%rip), %xmm0
	addsd	%xmm0, %xmm13
	movapd	%xmm10, %xmm0
	mulsd	.LC_11_6(%rip), %xmm0
	addsd	%xmm0, %xmm13
	/* P2 = -1/6 s1 + 5/6 s2 + 2/6 s3 */
	movapd	%xmm9, %xmm14
	mulsd	.LC_m1_6(%rip), %xmm14
	movapd	%xmm10, %xmm0
	mulsd	.LC_5_6(%rip), %xmm0
	addsd	%xmm0, %xmm14
	movapd	%xmm11, %xmm0
	mulsd	.LC_2_6(%rip), %xmm0
	addsd	%xmm0, %xmm14
	/* P3 = 2/6 s2 + 5/6 s3 - 1/6 s4 */
	movapd	%xmm10, %xmm15
	mulsd	.LC_2_6(%rip), %xmm15
	movapd	%xmm11, %xmm0
	mulsd	.LC_5_6(%rip), %xmm0
	addsd	%xmm0, %xmm15
	movapd	%xmm12, %xmm0
	mulsd	.LC_m1_6(%rip), %xmm0
	addsd	%xmm0, %xmm15

	/* a1=0.1B1, a2=0.6B2, a3=0.3B3 */
	movapd	%xmm3, %xmm1
	mulsd	.LC_01(%rip), %xmm1
	movapd	%xmm5, %xmm2
	mulsd	.LC_06(%rip), %xmm2
	movapd	%xmm6, %xmm4
	mulsd	.LC_03(%rip), %xmm4
	movapd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	addsd	%xmm4, %xmm0
	movsd	.LC_one(%rip), %xmm7
	divsd	%xmm0, %xmm7			/* inv */
	mulsd	%xmm7, %xmm1
	mulsd	%xmm7, %xmm2
	mulsd	%xmm7, %xmm4
	mulsd	%xmm13, %xmm1
	mulsd	%xmm14, %xmm2
	mulsd	%xmm15, %xmm4
	addsd	%xmm2, %xmm1
	addsd	%xmm4, %xmm1			/* up(raw) */
	movsd	FSAVE(%rsp), %xmm0
	mulsd	%xmm0, %xmm1
	movsd	.LC_one(%rip), %xmm2
	subsd	%xmm0, %xmm2
	mulsd	%xmm10, %xmm2
	addsd	%xmm2, %xmm1			/* up -> xmm1 */

	/* ================= um side ================= */
	/* R1 = -1/6 s0 + 5/6 s1 + 2/6 s2 */
	movapd	%xmm8, %xmm13
	mulsd	.LC_m1_6(%rip), %xmm13
	movapd	%xmm9, %xmm0
	mulsd	.LC_5_6(%rip), %xmm0
	addsd	%xmm0, %xmm13
	movapd	%xmm10, %xmm0
	mulsd	.LC_2_6(%rip), %xmm0
	addsd	%xmm0, %xmm13
	/* R2 = 2/6 s1 + 5/6 s2 - 1/6 s3 */
	movapd	%xmm9, %xmm14
	mulsd	.LC_2_6(%rip), %xmm14
	movapd	%xmm10, %xmm0
	mulsd	.LC_5_6(%rip), %xmm0
	addsd	%xmm0, %xmm14
	movapd	%xmm11, %xmm0
	mulsd	.LC_m1_6(%rip), %xmm0
	addsd	%xmm0, %xmm14
	/* R3 = 11/6 s2 - 7/6 s3 + 2/6 s4 */
	movapd	%xmm10, %xmm15
	mulsd	.LC_11_6(%rip), %xmm15
	movapd	%xmm11, %xmm0
	mulsd	.LC_m7_6(%rip), %xmm0
	addsd	%xmm0, %xmm15
	movapd	%xmm12, %xmm0
	mulsd	.LC_2_6(%rip), %xmm0
	addsd	%xmm0, %xmm15

	/* a1=0.3B1, a2=0.6B2, a3=0.1B3 */
	mulsd	.LC_03(%rip), %xmm3
	mulsd	.LC_06(%rip), %xmm5
	mulsd	.LC_01(%rip), %xmm6
	movapd	%xmm3, %xmm0
	addsd	%xmm5, %xmm0
	addsd	%xmm6, %xmm0
	movsd	.LC_one(%rip), %xmm7
	divsd	%xmm0, %xmm7			/* inv */
	mulsd	%xmm7, %xmm3
	mulsd	%xmm7, %xmm5
	mulsd	%xmm7, %xmm6
	mulsd	%xmm13, %xmm3
	mulsd	%xmm14, %xmm5
	mulsd	%xmm15, %xmm6
	addsd	%xmm5, %xmm3
	addsd	%xmm6, %xmm3			/* um(raw) */
	movsd	FSAVE(%rsp), %xmm0
	mulsd	%xmm0, %xmm3
	movsd	.LC_one(%rip), %xmm2
	subsd	%xmm0, %xmm2
	mulsd	%xmm10, %xmm2
	addsd	%xmm2, %xmm3			/* um -> xmm3 */

	/* if ((up-s2)*(s2-um) <= 0) up = um = s2 */
	movapd	%xmm1, %xmm4
	subsd	%xmm10, %xmm4
	movapd	%xmm10, %xmm5
	subsd	%xmm3, %xmm5
	mulsd	%xmm5, %xmm4
	xorpd	%xmm6, %xmm6
	comisd	%xmm6, %xmm4
	ja	.Lrec_keep
	movapd	%xmm10, %xmm1
	movapd	%xmm10, %xmm3
.Lrec_keep:
	movsd	%xmm1, QP(%rsp,%r9,8)
	movsd	%xmm3, QM(%rsp,%r9,8)

	addq	$8, %r10
	incq	%r9
	cmpq	$7, %r9
	jne	.Lrec_loop

	subq	$CELL, %r10			/* r10 = &Q(c,0) again */

	/* floors */
	movsd	SDENS(%rsp), %xmm0
	movsd	SPRES(%rsp), %xmm1
	movsd	QP+0(%rsp), %xmm2
	maxsd	%xmm0, %xmm2
	movsd	%xmm2, QP+0(%rsp)
	movsd	QP+32(%rsp), %xmm2
	maxsd	%xmm1, %xmm2
	movsd	%xmm2, QP+32(%rsp)
	movsd	QM+0(%rsp), %xmm2
	maxsd	%xmm0, %xmm2
	movsd	%xmm2, QM+0(%rsp)
	movsd	QM+32(%rsp), %xmm2
	maxsd	%xmm1, %xmm2
	movsd	%xmm2, QM+32(%rsp)

/* ------------------------- face work (c >= 0) ------------------------- */
	testq	%rbp, %rbp
	js	.Lcopy_prev

	leaq	(%rbp,%rbp,4), %rax		/* 5*c */
	leaq	(%r14,%rax,8), %rax
	movq	%rax, FPTR(%rsp)

	/* hll = hybrid && (shock[c] || shock[c+1]) */
	xorl	%eax, %eax
	testq	%r15, %r15
	jz	.Lhll_set
	cmpq	$0, (%r13,%rbp,8)
	jne	.Lhll_one
	cmpq	$0, 8(%r13,%rbp,8)
	je	.Lhll_set
.Lhll_one:
	movl	$1, %eax
.Lhll_set:
	movq	%rax, HLLF(%rsp)

	leaq	PREVP(%rsp), %rdi		/* L = prevp */
	leaq	QM(%rsp), %rsi			/* R = qm    */
	call	.Lriemann

	/* ---- artificial viscosity ---- */
	movq	%r10, %rcx			/* b = &Q(c,0)   */
	leaq	-CELL(%r10), %rax		/* a = &Q(c-1,0) */

	movsd	oVELX(%rax), %xmm0
	subsd	oVELX(%rcx), %xmm0		/* d = a.u - b.u */
	xorpd	%xmm1, %xmm1
	maxsd	%xmm1, %xmm0
	mulsd	CVISC(%rsp), %xmm0		/* avisc */

	movq	FPTR(%rsp), %rdx

	movsd	oDENS(%rax), %xmm2
	subsd	oDENS(%rcx), %xmm2
	mulsd	%xmm0, %xmm2
	addsd	0(%rdx), %xmm2
	movsd	%xmm2, 0(%rdx)

	movsd	oDENS(%rax), %xmm2
	mulsd	oVELX(%rax), %xmm2
	movsd	oDENS(%rcx), %xmm3
	mulsd	oVELX(%rcx), %xmm3
	subsd	%xmm3, %xmm2
	mulsd	%xmm0, %xmm2
	addsd	8(%rdx), %xmm2
	movsd	%xmm2, 8(%rdx)

	movsd	oDENS(%rax), %xmm2
	mulsd	oVELY(%rax), %xmm2
	movsd	oDENS(%rcx), %xmm3
	mulsd	oVELY(%rcx), %xmm3
	subsd	%xmm3, %xmm2
	mulsd	%xmm0, %xmm2
	addsd	16(%rdx), %xmm2
	movsd	%xmm2, 16(%rdx)

	movsd	oDENS(%rax), %xmm2
	mulsd	oVELZ(%rax), %xmm2
	movsd	oDENS(%rcx), %xmm3
	mulsd	oVELZ(%rcx), %xmm3
	subsd	%xmm3, %xmm2
	mulsd	%xmm0, %xmm2
	addsd	24(%rdx), %xmm2
	movsd	%xmm2, 24(%rdx)

	/* ea = a.r*0.5*(u^2+v^2+w^2) + a.rhoe */
	movsd	oVELX(%rax), %xmm2
	mulsd	%xmm2, %xmm2
	movsd	oVELY(%rax), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2
	movsd	oVELZ(%rax), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2
	movsd	oDENS(%rax), %xmm5
	mulsd	.LC_05(%rip), %xmm5
	mulsd	%xmm5, %xmm2
	addsd	oRHOE(%rax), %xmm2		/* ea */

	movsd	oVELX(%rcx), %xmm4
	mulsd	%xmm4, %xmm4
	movsd	oVELY(%rcx), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm4
	movsd	oVELZ(%rcx), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm4
	movsd	oDENS(%rcx), %xmm5
	mulsd	.LC_05(%rip), %xmm5
	mulsd	%xmm5, %xmm4
	addsd	oRHOE(%rcx), %xmm4		/* eb */

	subsd	%xmm4, %xmm2
	mulsd	%xmm0, %xmm2
	addsd	32(%rdx), %xmm2
	movsd	%xmm2, 32(%rdx)

.Lcopy_prev:
	movsd	QP+0(%rsp), %xmm0
	movsd	%xmm0, PREVP+0(%rsp)
	movsd	QP+8(%rsp), %xmm0
	movsd	%xmm0, PREVP+8(%rsp)
	movsd	QP+16(%rsp), %xmm0
	movsd	%xmm0, PREVP+16(%rsp)
	movsd	QP+24(%rsp), %xmm0
	movsd	%xmm0, PREVP+24(%rsp)
	movsd	QP+32(%rsp), %xmm0
	movsd	%xmm0, PREVP+32(%rsp)
	movsd	QP+40(%rsp), %xmm0
	movsd	%xmm0, PREVP+40(%rsp)
	movsd	QP+48(%rsp), %xmm0
	movsd	%xmm0, PREVP+48(%rsp)

	incq	%rbp
	cmpq	%r12, %rbp
	jle	.Lcloop

	addq	$FRAME, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

/* ====================================================================
 * local subroutine .Lriemann
 *   rdi = L, rsi = R
 *   reads HLLF, TINY, FPTR from the frame (shifted by S8)
 *   clobbers rax, rdx, r8, r9, xmm0-xmm15
 * ==================================================================== */
.Lriemann:
	movsd	TINY+S8(%rsp), %xmm15
	xorpd	%xmm14, %xmm14

	/* if any of rL,rR,pL,pR is in (0,tiny) -> zero flux */
	movsd	oDENS(%rdi), %xmm4
	comisd	%xmm15, %xmm4
	jae	.Lrm_t2
	comisd	%xmm14, %xmm4
	ja	.Lrm_zero
.Lrm_t2:
	movsd	oDENS(%rsi), %xmm4
	comisd	%xmm15, %xmm4
	jae	.Lrm_t3
	comisd	%xmm14, %xmm4
	ja	.Lrm_zero
.Lrm_t3:
	movsd	oPRES(%rdi), %xmm4
	comisd	%xmm15, %xmm4
	jae	.Lrm_t4
	comisd	%xmm14, %xmm4
	ja	.Lrm_zero
.Lrm_t4:
	movsd	oPRES(%rsi), %xmm4
	comisd	%xmm15, %xmm4
	jae	.Lrm_go
	comisd	%xmm14, %xmm4
	ja	.Lrm_zero
	jmp	.Lrm_go

.Lrm_zero:
	movq	FPTR+S8(%rsp), %rdx
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, 0(%rdx)
	movsd	%xmm0, 8(%rdx)
	movsd	%xmm0, 16(%rdx)
	movsd	%xmm0, 24(%rdx)
	movsd	%xmm0, 32(%rdx)
	ret

.Lrm_go:
	/* sound speeds */
	movsd	oGAMC(%rdi), %xmm0
	mulsd	oPRES(%rdi), %xmm0
	divsd	oDENS(%rdi), %xmm0
	sqrtsd	%xmm0, %xmm0			/* cL */
	movsd	oGAMC(%rsi), %xmm1
	mulsd	oPRES(%rsi), %xmm1
	divsd	oDENS(%rsi), %xmm1
	sqrtsd	%xmm1, %xmm1			/* cR */

	movsd	oVELX(%rdi), %xmm2		/* uL */
	movsd	oVELX(%rsi), %xmm3		/* uR */
	movapd	%xmm2, %xmm4
	subsd	%xmm0, %xmm4
	movapd	%xmm3, %xmm5
	subsd	%xmm1, %xmm5
	/* SL = (uL-cL < uR-cR) ? uL-cL : uR-cR */
	comisd	%xmm5, %xmm4
	jb	.Lrm_slok
	movapd	%xmm5, %xmm4
.Lrm_slok:
	movapd	%xmm2, %xmm6
	addsd	%xmm0, %xmm6
	movapd	%xmm3, %xmm7
	addsd	%xmm1, %xmm7
	/* SR = (uL+cL > uR+cR) ? uL+cL : uR+cR */
	comisd	%xmm7, %xmm6
	ja	.Lrm_srok
	movapd	%xmm7, %xmm6
.Lrm_srok:
	movapd	%xmm4, %xmm12			/* SL */
	movapd	%xmm6, %xmm13			/* SR */

	/* ---------------- UL ---------------- */
	movsd	oDENS(%rdi), %xmm8
	movsd	%xmm8, UL_+0+S8(%rsp)
	movapd	%xmm8, %xmm9
	mulsd	oVELX(%rdi), %xmm9
	movsd	%xmm9, UL_+8+S8(%rsp)
	movapd	%xmm8, %xmm9
	mulsd	oVELY(%rdi), %xmm9
	movsd	%xmm9, UL_+16+S8(%rsp)
	movapd	%xmm8, %xmm9
	mulsd	oVELZ(%rdi), %xmm9
	movsd	%xmm9, UL_+24+S8(%rsp)
	movsd	oVELX(%rdi), %xmm9
	mulsd	%xmm9, %xmm9
	movsd	oVELY(%rdi), %xmm10
	mulsd	%xmm10, %xmm10
	addsd	%xmm10, %xmm9
	movsd	oVELZ(%rdi), %xmm10
	mulsd	%xmm10, %xmm10
	addsd	%xmm10, %xmm9			/* u2L */
	movsd	.LC_05(%rip), %xmm10
	mulsd	%xmm8, %xmm10			/* 0.5*rL */
	mulsd	%xmm10, %xmm9
	addsd	oRHOE(%rdi), %xmm9
	movsd	%xmm9, UL_+32+S8(%rsp)

	/* ---------------- UR ---------------- */
	movsd	oDENS(%rsi), %xmm8
	movsd	%xmm8, UR_+0+S8(%rsp)
	movapd	%xmm8, %xmm9
	mulsd	oVELX(%rsi), %xmm9
	movsd	%xmm9, UR_+8+S8(%rsp)
	movapd	%xmm8, %xmm9
	mulsd	oVELY(%rsi), %xmm9
	movsd	%xmm9, UR_+16+S8(%rsp)
	movapd	%xmm8, %xmm9
	mulsd	oVELZ(%rsi), %xmm9
	movsd	%xmm9, UR_+24+S8(%rsp)
	movsd	oVELX(%rsi), %xmm9
	mulsd	%xmm9, %xmm9
	movsd	oVELY(%rsi), %xmm10
	mulsd	%xmm10, %xmm10
	addsd	%xmm10, %xmm9
	movsd	oVELZ(%rsi), %xmm10
	mulsd	%xmm10, %xmm10
	addsd	%xmm10, %xmm9			/* u2R */
	movsd	.LC_05(%rip), %xmm10
	mulsd	%xmm8, %xmm10
	mulsd	%xmm10, %xmm9
	addsd	oRHOE(%rsi), %xmm9
	movsd	%xmm9, UR_+32+S8(%rsp)

	/* ---------------- FL ---------------- */
	movsd	oDENS(%rdi), %xmm8
	mulsd	oVELX(%rdi), %xmm8		/* FL[0] */
	movsd	%xmm8, FL_+0+S8(%rsp)
	movapd	%xmm8, %xmm9
	mulsd	oVELX(%rdi), %xmm9
	addsd	oPRES(%rdi), %xmm9
	movsd	%xmm9, FL_+8+S8(%rsp)
	movapd	%xmm8, %xmm9
	mulsd	oVELY(%rdi), %xmm9
	movsd	%xmm9, FL_+16+S8(%rsp)
	movapd	%xmm8, %xmm9
	mulsd	oVELZ(%rdi), %xmm9
	movsd	%xmm9, FL_+24+S8(%rsp)
	movsd	UL_+32+S8(%rsp), %xmm9
	addsd	oPRES(%rdi), %xmm9
	mulsd	oVELX(%rdi), %xmm9
	movsd	%xmm9, FL_+32+S8(%rsp)

	/* ---------------- FR ---------------- */
	movsd	oDENS(%rsi), %xmm8
	mulsd	oVELX(%rsi), %xmm8
	movsd	%xmm8, FR_+0+S8(%rsp)
	movapd	%xmm8, %xmm9
	mulsd	oVELX(%rsi), %xmm9
	addsd	oPRES(%rsi), %xmm9
	movsd	%xmm9, FR_+8+S8(%rsp)
	movapd	%xmm8, %xmm9
	mulsd	oVELY(%rsi), %xmm9
	movsd	%xmm9, FR_+16+S8(%rsp)
	movapd	%xmm8, %xmm9
	mulsd	oVELZ(%rsi), %xmm9
	movsd	%xmm9, FR_+24+S8(%rsp)
	movsd	UR_+32+S8(%rsp), %xmm9
	addsd	oPRES(%rsi), %xmm9
	mulsd	oVELX(%rsi), %xmm9
	movsd	%xmm9, FR_+32+S8(%rsp)

	movq	FPTR+S8(%rsp), %rdx
	xorpd	%xmm14, %xmm14

	cmpq	$0, HLLF+S8(%rsp)
	je	.Lrm_hllc

/* ------------------------------ HLL ------------------------------ */
	comisd	%xmm14, %xmm12			/* SL > 0 ? */
	ja	.Lrm_copyFL
	comisd	%xmm13, %xmm14			/* 0 > SR ? */
	ja	.Lrm_copyFR
	movapd	%xmm13, %xmm11
	subsd	%xmm12, %xmm11			/* SR - SL */
	movapd	%xmm13, %xmm10
	mulsd	%xmm12, %xmm10			/* SR*SL   */
	xorl	%eax, %eax
.Lrm_hll_loop:
	movsd	FL_+S8(%rsp,%rax,8), %xmm0
	mulsd	%xmm13, %xmm0
	movsd	FR_+S8(%rsp,%rax,8), %xmm1
	mulsd	%xmm12, %xmm1
	subsd	%xmm1, %xmm0
	movsd	UR_+S8(%rsp,%rax,8), %xmm2
	subsd	UL_+S8(%rsp,%rax,8), %xmm2
	mulsd	%xmm10, %xmm2
	addsd	%xmm2, %xmm0
	divsd	%xmm11, %xmm0
	movsd	%xmm0, (%rdx,%rax,8)
	incq	%rax
	cmpq	$5, %rax
	jne	.Lrm_hll_loop
	ret

.Lrm_copyFL:
	xorl	%eax, %eax
.Lrm_cfl:
	movsd	FL_+S8(%rsp,%rax,8), %xmm0
	movsd	%xmm0, (%rdx,%rax,8)
	incq	%rax
	cmpq	$5, %rax
	jne	.Lrm_cfl
	ret

.Lrm_copyFR:
	xorl	%eax, %eax
.Lrm_cfr:
	movsd	FR_+S8(%rsp,%rax,8), %xmm0
	movsd	%xmm0, (%rdx,%rax,8)
	incq	%rax
	cmpq	$5, %rax
	jne	.Lrm_cfr
	ret

/* ------------------------------ HLLC ------------------------------ */
.Lrm_hllc:
	comisd	%xmm14, %xmm12			/* SL >= 0 ? */
	jae	.Lrm_copyFL

	/* nR = SR - uR ; nL = SL - uL */
	movapd	%xmm13, %xmm0
	subsd	oVELX(%rsi), %xmm0		/* nR */
	movapd	%xmm12, %xmm1
	subsd	oVELX(%rdi), %xmm1		/* nL */
	movsd	oDENS(%rsi), %xmm2
	mulsd	%xmm0, %xmm2			/* rR*nR */
	movsd	oDENS(%rdi), %xmm3
	mulsd	%xmm1, %xmm3			/* rL*nL */
	movapd	%xmm2, %xmm4
	mulsd	oVELX(%rsi), %xmm4		/* rR*uR*nR */
	movapd	%xmm3, %xmm5
	mulsd	oVELX(%rdi), %xmm5		/* rL*uL*nL */
	subsd	%xmm5, %xmm4
	addsd	oPRES(%rdi), %xmm4
	subsd	oPRES(%rsi), %xmm4		/* numerator   */
	movapd	%xmm2, %xmm5
	subsd	%xmm3, %xmm5			/* denominator */
	divsd	%xmm5, %xmm4			/* qs -> xmm4  */

	/* ps = rL*nL*(qs-uL) + pL */
	movapd	%xmm4, %xmm6
	subsd	oVELX(%rdi), %xmm6
	mulsd	%xmm3, %xmm6
	addsd	oPRES(%rdi), %xmm6		/* ps -> xmm6 */

	comisd	%xmm14, %xmm4			/* qs >= 0 ? */
	jb	.Lrm_hllc_right

	movapd	%xmm12, %xmm7
	subsd	%xmm4, %xmm7			/* dL = SL - qs */
	movapd	%xmm1, %xmm8			/* nL */
	leaq	UL_+S8(%rsp), %r8
	leaq	FL_+S8(%rsp), %r9
	movapd	%xmm12, %xmm9			/* S = SL */
	movsd	oPRES(%rdi), %xmm10		/* pL */
	movsd	oVELX(%rdi), %xmm11		/* uL */
	jmp	.Lrm_hllc_star

.Lrm_hllc_right:
	comisd	%xmm14, %xmm13			/* SR >= 0 ? */
	jb	.Lrm_copyFR
	movapd	%xmm13, %xmm7
	subsd	%xmm4, %xmm7			/* dR = SR - qs */
	movapd	%xmm0, %xmm8			/* nR */
	leaq	UR_+S8(%rsp), %r8
	leaq	FR_+S8(%rsp), %r9
	movapd	%xmm13, %xmm9			/* S = SR */
	movsd	oPRES(%rsi), %xmm10		/* pR */
	movsd	oVELX(%rsi), %xmm11		/* uR */

.Lrm_hllc_star:
	movapd	%xmm8, %xmm2
	divsd	%xmm7, %xmm2			/* n/d */
	movsd	0(%r8), %xmm0
	mulsd	%xmm2, %xmm0
	movsd	%xmm0, US_+0+S8(%rsp)
	movapd	%xmm0, %xmm1
	mulsd	%xmm4, %xmm1
	movsd	%xmm1, US_+8+S8(%rsp)
	movsd	16(%r8), %xmm1
	mulsd	%xmm2, %xmm1
	movsd	%xmm1, US_+16+S8(%rsp)
	movsd	24(%r8), %xmm1
	mulsd	%xmm2, %xmm1
	movsd	%xmm1, US_+24+S8(%rsp)
	movsd	32(%r8), %xmm1
	mulsd	%xmm2, %xmm1
	movapd	%xmm6, %xmm3
	mulsd	%xmm4, %xmm3			/* ps*qs */
	mulsd	%xmm11, %xmm10			/* p*u   */
	subsd	%xmm10, %xmm3
	divsd	%xmm7, %xmm3
	addsd	%xmm3, %xmm1
	movsd	%xmm1, US_+32+S8(%rsp)

	xorl	%eax, %eax
.Lrm_star_loop:
	movsd	US_+S8(%rsp,%rax,8), %xmm0
	subsd	(%r8,%rax,8), %xmm0
	mulsd	%xmm9, %xmm0
	addsd	(%r9,%rax,8), %xmm0
	movsd	%xmm0, (%rdx,%rax,8)
	incq	%rax
	cmpq	$5, %rax
	jne	.Lrm_star_loop
	ret

	.size	spark_faceflux, .-spark_faceflux

/* ============================ constants ============================ */
	.section	.rodata
	.align	16
.LC_absmask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.align	8
.LC_one:	.double	1.0
.LC_three:	.double	3.0
.LC_four:	.double	4.0
.LC_05:		.double	0.5
.LC_025:	.double	0.25
.LC_085:	.double	0.85
.LC_075:	.double	0.75
.LC_d010:	.double	0.099999999999999978	/* 0.85 - 0.75 in double */
.LC_d050:	.double	0.5			/* 0.75 - 0.25 (exact)   */
.LC_1em99:	.double	1e-99
.LC_1em36:	.double	1e-36
.LC_1312:	.double	1.0833333333333333	/* 13.0/12.0 */
.LC_01:		.double	0.1
.LC_03:		.double	0.3
.LC_06:		.double	0.6
.LC_2_6:	.double	0.33333333333333331	/*  2.0/6.0 */
.LC_m7_6:	.double	-1.1666666666666667	/* -7.0/6.0 */
.LC_11_6:	.double	1.8333333333333333	/* 11.0/6.0 */
.LC_m1_6:	.double	-0.16666666666666666	/* -1.0/6.0 */
.LC_5_6:	.double	0.83333333333333337	/*  5.0/6.0 */
	.section	.note.GNU-stack,"",@progbits
