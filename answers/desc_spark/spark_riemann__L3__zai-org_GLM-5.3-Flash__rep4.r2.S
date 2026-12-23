/*
 * spark_riemann: HLLC/HLLE approximate Riemann solver fluxes.
 *
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny,
 *                    double *flux)
 *
 * System V AMD64: rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid,
 *                 xmm0 = tiny, r9 = flux.
 *
 * For face f (0..n): left state  = qp + 7*f   (right-face state of cell f-1)
 *                    right state = qm + 7*f+7 (left-face state of cell f)
 */

	.text
	.globl	spark_riemann
	.type	spark_riemann, @function

	.section .rodata
	.align	16
.Lchalf:
	.double	0.5

	.text
spark_riemann:
	endbr64
	/*
	 * Stack frame (offsets from %rsp):
	 *    0   : UL[0..4]   left conserved state
	 *    40  : UR[0..4]   right conserved state
	 *    80  : FL[0..4]   left physical flux
	 *    120 : FR[0..4]   right physical flux
	 *    160 : EL         left total energy
	 *    168 : ER         right total energy
	 *    176 : SL         left  wave speed
	 *    184 : SR         right wave speed
	 *    192 : qs         contact speed (also used as ieR scratch early on)
	 *    200 : ps         contact pressure
	 *    216 : STAR[0..4] star state of selected side
	 *    256 : saved qm pointer
	 *    264 : saved hybrid flag
	 *    272 : saved tiny
	 */
	sub	$288, %rsp
	mov	%rsi, 256(%rsp)			/* save qm pointer                */
	mov	%r8, 264(%rsp)			/* save hybrid flag               */
	movsd	%xmm0, 272(%rsp)		/* save tiny                      */
	lea	1(%rdi), %rdi			/* number of faces = n + 1        */
	xor	%r10d, %r10d			/* f = 0                          */

.Lloop:
	mov	256(%rsp), %rsi			/* restore qm pointer             */
	movsd	272(%rsp), %xmm0		/* restore tiny                   */

	/* rax = 56*f (byte offset in qp/qm), r11 = 40*f (byte offset in flux) */
	mov	%r10, %rax
	shl	$3, %rax
	sub	%r10, %rax
	shl	$3, %rax
	mov	%r10, %r11
	shl	$2, %r11
	add	%r10, %r11
	shl	$3, %r11

	/* ---- load left state (qp + 56*f) and right state (qm + 56*f + 56) */
	movsd	(%rdx,%rax), %xmm1		/* rhoL */
	movsd	8(%rdx,%rax), %xmm2		/* uL   */
	movsd	16(%rdx,%rax), %xmm3		/* vL   */
	movsd	24(%rdx,%rax), %xmm4		/* wL   */
	movsd	32(%rdx,%rax), %xmm5		/* pL   */
	movsd	40(%rdx,%rax), %xmm6		/* gL   */
	movsd	48(%rdx,%rax), %xmm7		/* ieL  */
	movsd	56(%rsi,%rax), %xmm8		/* rhoR */
	movsd	64(%rsi,%rax), %xmm9		/* uR   */
	movsd	72(%rsi,%rax), %xmm10		/* vR   */
	movsd	80(%rsi,%rax), %xmm11		/* wR   */
	movsd	88(%rsi,%rax), %xmm12		/* pR   */
	movsd	96(%rsi,%rax), %xmm13		/* gR   */
	movsd	104(%rsi,%rax), %xmm14		/* ieR  */

	/* flux destination base for this face */
	lea	(%r9,%r11), %rsi

	/* zero flux if any of rhoL,pL,rhoR,pR is strictly in (0, tiny) */
	pxor	%xmm15, %xmm15
	comisd	%xmm0, %xmm1
	jae	.Lck1
	comisd	%xmm15, %xmm1
	ja	.Lzeroflux
.Lck1:
	comisd	%xmm0, %xmm5
	jae	.Lck2
	comisd	%xmm15, %xmm5
	ja	.Lzeroflux
.Lck2:
	comisd	%xmm0, %xmm8
	jae	.Lck3
	comisd	%xmm15, %xmm8
	ja	.Lzeroflux
.Lck3:
	comisd	%xmm0, %xmm12
	jae	.Lck4
	comisd	%xmm15, %xmm12
	ja	.Lzeroflux
.Lck4:
	/* ---- sound speeds sqrt(gamma*p/rho) */
	mulsd	%xmm5, %xmm6			/* gL*pL   */
	divsd	%xmm1, %xmm6			/* /rhoL   */
	sqrtsd	%xmm6, %xmm6			/* csL     */
	mulsd	%xmm12, %xmm13			/* gR*pR   */
	divsd	%xmm8, %xmm13
	sqrtsd	%xmm13, %xmm13			/* csR     */

	/* ---- total energies E = 0.5*rho*(u^2+v^2+w^2) + ie */
	movsd	%xmm14, 192(%rsp)		/* spill ieR */
	movsd	%xmm2, %xmm15
	mulsd	%xmm2, %xmm15			/* uL^2     */
	movsd	%xmm3, %xmm14
	mulsd	%xmm3, %xmm14			/* vL^2     */
	addsd	%xmm14, %xmm15
	movsd	%xmm4, %xmm14
	mulsd	%xmm4, %xmm14			/* wL^2     */
	addsd	%xmm14, %xmm15
	mulsd	%xmm1, %xmm15			/* *rhoL    */
	mulsd	.Lchalf(%rip), %xmm15		/* *0.5     */
	addsd	%xmm7, %xmm15			/* + ieL    */
	movsd	%xmm15, 160(%rsp)		/* EL       */
	movsd	%xmm9, %xmm15
	mulsd	%xmm9, %xmm15			/* uR^2     */
	movsd	%xmm10, %xmm14
	mulsd	%xmm10, %xmm14			/* vR^2     */
	addsd	%xmm14, %xmm15
	movsd	%xmm11, %xmm14
	mulsd	%xmm11, %xmm14			/* wR^2     */
	addsd	%xmm14, %xmm15
	mulsd	%xmm8, %xmm15			/* *rhoR    */
	mulsd	.Lchalf(%rip), %xmm15
	addsd	192(%rsp), %xmm15		/* + ieR    */
	movsd	%xmm15, 168(%rsp)		/* ER       */

	/* ---- Davis wave speeds */
	movsd	%xmm2, %xmm14
	subsd	%xmm6, %xmm14			/* uL - csL */
	movsd	%xmm9, %xmm15
	subsd	%xmm13, %xmm15			/* uR - csR */
	minsd	%xmm15, %xmm14			/* SL       */
	movsd	%xmm14, 176(%rsp)
	addsd	%xmm2, %xmm6			/* uL + csL */
	addsd	%xmm9, %xmm13			/* uR + csR */
	maxsd	%xmm13, %xmm6			/* SR       */
	movsd	%xmm6, 184(%rsp)

	/* ---- left conserved U_L = (rho, rho*u, rho*v, rho*w, E) */
	movsd	%xmm1, (%rsp)
	movsd	%xmm1, %xmm15
	mulsd	%xmm2, %xmm15
	movsd	%xmm15, 8(%rsp)
	movsd	%xmm1, %xmm15
	mulsd	%xmm3, %xmm15
	movsd	%xmm15, 16(%rsp)
	movsd	%xmm1, %xmm15
	mulsd	%xmm4, %xmm15
	movsd	%xmm15, 24(%rsp)
	movsd	160(%rsp), %xmm15		/* EL       */
	movsd	%xmm15, 32(%rsp)

	/* ---- left physical flux F_L = (rho*u, rho*u^2+p, rho*u*v, rho*u*w, (E+p)*u) */
	movsd	%xmm1, %xmm15
	mulsd	%xmm2, %xmm15			/* rhoL*uL  */
	movsd	%xmm15, 80(%rsp)
	mulsd	%xmm2, %xmm15
	addsd	%xmm5, %xmm15
	movsd	%xmm15, 88(%rsp)
	movsd	%xmm1, %xmm15
	mulsd	%xmm2, %xmm15
	mulsd	%xmm3, %xmm15
	movsd	%xmm15, 96(%rsp)
	movsd	%xmm1, %xmm15
	mulsd	%xmm2, %xmm15
	mulsd	%xmm4, %xmm15			/* rhoL*uL*wL */
	movsd	%xmm15, 104(%rsp)
	movsd	160(%rsp), %xmm15		/* EL       */
	addsd	%xmm5, %xmm15
	mulsd	%xmm2, %xmm15
	movsd	%xmm15, 112(%rsp)

	/* ---- right conserved U_R and right physical flux F_R */
	movsd	%xmm8, 40(%rsp)
	movsd	%xmm8, %xmm15
	mulsd	%xmm9, %xmm15
	movsd	%xmm15, 48(%rsp)
	movsd	%xmm8, %xmm15
	mulsd	%xmm10, %xmm15
	movsd	%xmm15, 56(%rsp)
	movsd	%xmm8, %xmm15
	mulsd	%xmm11, %xmm15
	movsd	%xmm15, 64(%rsp)
	movsd	168(%rsp), %xmm15		/* ER       */
	movsd	%xmm15, 72(%rsp)

	movsd	%xmm8, %xmm15
	mulsd	%xmm9, %xmm15
	movsd	%xmm15, 120(%rsp)
	mulsd	%xmm9, %xmm15
	addsd	%xmm12, %xmm15
	movsd	%xmm15, 128(%rsp)
	movsd	%xmm8, %xmm15
	mulsd	%xmm9, %xmm15
	mulsd	%xmm10, %xmm15
	movsd	%xmm15, 136(%rsp)
	movsd	%xmm8, %xmm15
	mulsd	%xmm9, %xmm15
	mulsd	%xmm11, %xmm15			/* rhoR*uR*wR */
	movsd	%xmm15, 144(%rsp)
	movsd	168(%rsp), %xmm15		/* ER       */
	addsd	%xmm12, %xmm15
	mulsd	%xmm9, %xmm15
	movsd	%xmm15, 152(%rsp)

	/* ---- HLLE if hybrid && (shock[f] || shock[f+1]) */
	mov	264(%rsp), %r8			/* restore hybrid */
	test	%r8, %r8
	jz	.Lhllc
	mov	(%rcx,%r10,8), %rax
	or	8(%rcx,%r10,8), %rax
	jz	.Lhllc

	/* ================= HLLE ================= */
	movsd	176(%rsp), %xmm0		/* SL */
	movsd	184(%rsp), %xmm1		/* SR */
	pxor	%xmm2, %xmm2
	comisd	%xmm2, %xmm0
	ja	.Lfluxleft			/* SL > 0  -> left physical flux  */
	comisd	%xmm2, %xmm1
	jb	.Lfluxright			/* SR < 0  -> right physical flux */
	/* (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
	movsd	%xmm1, %xmm3
	mulsd	%xmm0, %xmm3			/* SR*SL    */
	movsd	%xmm1, %xmm4
	subsd	%xmm0, %xmm4			/* SR-SL    */
	xor	%eax, %eax
1:
	movsd	40(%rsp,%rax), %xmm5
	subsd	(%rsp,%rax), %xmm5		/* UR-UL            */
	mulsd	%xmm3, %xmm5			/* SR*SL*(UR-UL)    */
	movsd	%xmm1, %xmm6
	mulsd	80(%rsp,%rax), %xmm6		/* SR*FL            */
	movsd	%xmm0, %xmm7
	mulsd	120(%rsp,%rax), %xmm7		/* SL*FR            */
	subsd	%xmm7, %xmm6
	addsd	%xmm5, %xmm6
	divsd	%xmm4, %xmm6
	movsd	%xmm6, (%rsi,%rax)
	add	$8, %rax
	cmp	$40, %rax
	jl	1b
	jmp	.Lnext

	/* ================= HLLC ================= */
.Lhllc:
	mov	256(%rsp), %r8			/* qm pointer for right-side reloads */
	/* recompute rax = 56*f (may have been clobbered by shock test) */
	mov	%r10, %rax
	shl	$3, %rax
	sub	%r10, %rax
	shl	$3, %rax

	movsd	176(%rsp), %xmm0		/* SL */
	pxor	%xmm15, %xmm15
	comisd	%xmm15, %xmm0
	jae	.Lfluxleft			/* SL >= 0 -> left physical flux */

	/* contact speed qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR)
	                     / (rhoR*(SR-uR) - rhoL*(SL-uL))                    */
	movsd	184(%rsp), %xmm3		/* SR       */
	subsd	%xmm9, %xmm3			/* SR-uR    */
	movsd	%xmm8, %xmm4
	mulsd	%xmm3, %xmm4			/* rhoR*(SR-uR)  (den part) */
	movsd	%xmm4, %xmm6
	mulsd	%xmm9, %xmm6			/* rhoR*uR*(SR-uR)               */
	movsd	176(%rsp), %xmm7		/* SL       */
	subsd	%xmm2, %xmm7			/* SL-uL    */
	movsd	%xmm1, %xmm10
	mulsd	%xmm7, %xmm10			/* rhoL*(SL-uL)  (den part) */
	movsd	%xmm10, %xmm11
	mulsd	%xmm2, %xmm11			/* rhoL*uL*(SL-uL)               */
	subsd	%xmm10, %xmm4			/* denom    */
	subsd	%xmm11, %xmm6			/* numR-numL  */
	subsd	%xmm12, %xmm6			/*   - pR     */
	addsd	%xmm5, %xmm6			/*   + pL     */
	divsd	%xmm4, %xmm6			/* qs       */
	movsd	%xmm6, 192(%rsp)

	/* contact pressure ps = rhoL*(SL-uL)*(qs-uL) + pL */
	movsd	%xmm6, %xmm14
	subsd	%xmm2, %xmm14			/* qs-uL    */
	mulsd	%xmm14, %xmm7			/* (SL-uL)*(qs-uL) */
	mulsd	%xmm1, %xmm7			/* * rhoL          */
	addsd	%xmm5, %xmm7			/* + pL            */
	movsd	%xmm7, 200(%rsp)

	pxor	%xmm15, %xmm15
	comisd	%xmm15, %xmm6
	jae	.Lhllcleft			/* qs >= 0 -> left, S = SL       */
	movsd	184(%rsp), %xmm14		/* SR       */
	comisd	%xmm15, %xmm14
	jae	.Lhllcright			/* qs < 0 && SR >= 0 -> right, S = SR */
	jmp	.Lfluxright			/* SR < 0 -> right physical flux */

.Lhllcleft:
	/* left side, S = SL : r = (S-uL)/(S-qs) */
	movsd	176(%rsp), %xmm6		/* S        */
	movsd	%xmm6, %xmm0
	subsd	%xmm2, %xmm0			/* S - uL   */
	movsd	%xmm6, %xmm7
	subsd	192(%rsp), %xmm7		/* S - qs   */
	divsd	%xmm7, %xmm0			/* r        */
	/* star4 = EL*r + (ps*qs - pL*uL)/(S-qs) */
	movsd	160(%rsp), %xmm4		/* EL       */
	mulsd	%xmm0, %xmm4			/* EL*r     */
	movsd	200(%rsp), %xmm14		/* ps       */
	mulsd	192(%rsp), %xmm14		/* ps*qs    */
	movsd	%xmm5, %xmm3
	mulsd	%xmm2, %xmm3			/* pL*uL    */
	subsd	%xmm3, %xmm14
	divsd	%xmm7, %xmm14
	addsd	%xmm14, %xmm4			/* star4    */
	movsd	%xmm4, 248(%rsp)
	/* star0..3 = (rho*r, rho*r*qs, rho*v*r, rho*w*r) */
	movsd	%xmm1, %xmm4
	mulsd	%xmm0, %xmm4			/* rhoL*r   */
	movsd	%xmm4, 216(%rsp)		/* star0    */
	mulsd	192(%rsp), %xmm4		/* *qs      */
	movsd	%xmm4, 224(%rsp)		/* star1    */
	movsd	%xmm1, %xmm3
	mulsd	16(%rdx,%rax), %xmm3		/* rhoL*vL  */
	mulsd	%xmm0, %xmm3
	movsd	%xmm3, 232(%rsp)		/* star2    */
	movsd	%xmm1, %xmm3
	mulsd	24(%rdx,%rax), %xmm3		/* rhoL*wL  */
	mulsd	%xmm0, %xmm3
	movsd	%xmm3, 240(%rsp)		/* star3    */
	/* flux = FL + S*(star - UL) */
	xor	%eax, %eax
1:
	movsd	216(%rsp,%rax), %xmm3
	subsd	(%rsp,%rax), %xmm3		/* star-U_L */
	mulsd	%xmm6, %xmm3			/* *S       */
	addsd	80(%rsp,%rax), %xmm3		/* + FL     */
	movsd	%xmm3, (%rsi,%rax)
	add	$8, %rax
	cmp	$40, %rax
	jl	1b
	jmp	.Lnext

.Lhllcright:
	/* right side, S = SR : r = (S-uR)/(S-qs) */
	movsd	184(%rsp), %xmm6		/* S        */
	movsd	%xmm6, %xmm0
	subsd	%xmm9, %xmm0			/* S - uR   */
	movsd	%xmm6, %xmm7
	subsd	192(%rsp), %xmm7		/* S - qs   */
	divsd	%xmm7, %xmm0			/* r        */
	/* star4 = ER*r + (ps*qs - pR*uR)/(S-qs) */
	movsd	168(%rsp), %xmm1		/* ER       */
	mulsd	%xmm0, %xmm1			/* ER*r     */
	movsd	200(%rsp), %xmm14		/* ps       */
	mulsd	192(%rsp), %xmm14		/* ps*qs    */
	movsd	%xmm12, %xmm2
	mulsd	%xmm9, %xmm2			/* pR*uR    */
	subsd	%xmm2, %xmm14
	divsd	%xmm7, %xmm14
	addsd	%xmm14, %xmm1			/* star4    */
	movsd	%xmm1, 248(%rsp)
	/* star0..3 */
	movsd	%xmm8, %xmm2
	mulsd	%xmm0, %xmm2			/* rhoR*r   */
	movsd	%xmm2, 216(%rsp)		/* star0    */
	mulsd	192(%rsp), %xmm2		/* *qs      */
	movsd	%xmm2, 224(%rsp)		/* star1    */
	movsd	%xmm8, %xmm2
	mulsd	72(%r8,%rax), %xmm2		/* rhoR*vR  */
	mulsd	%xmm0, %xmm2
	movsd	%xmm2, 232(%rsp)		/* star2    */
	movsd	%xmm8, %xmm2
	mulsd	80(%r8,%rax), %xmm2		/* rhoR*wR  */
	mulsd	%xmm0, %xmm2
	movsd	%xmm2, 240(%rsp)		/* star3    */
	/* flux = FR + S*(star - UR) */
	xor	%eax, %eax
1:
	movsd	216(%rsp,%rax), %xmm2
	subsd	40(%rsp,%rax), %xmm2		/* star-U_R */
	mulsd	%xmm6, %xmm2			/* *S       */
	addsd	120(%rsp,%rax), %xmm2		/* + FR     */
	movsd	%xmm2, (%rsi,%rax)
	add	$8, %rax
	cmp	$40, %rax
	jl	1b
	jmp	.Lnext

/* -------- trivial flux selection helpers -------- */
.Lfluxleft:
	xor	%eax, %eax
1:
	movsd	80(%rsp,%rax), %xmm0
	movsd	%xmm0, (%rsi,%rax)
	add	$8, %rax
	cmp	$40, %rax
	jl	1b
	jmp	.Lnext

.Lfluxright:
	xor	%eax, %eax
1:
	movsd	120(%rsp,%rax), %xmm0
	movsd	%xmm0, (%rsi,%rax)
	add	$8, %rax
	cmp	$40, %rax
	jl	1b
	jmp	.Lnext

.Lzeroflux:
	pxor	%xmm0, %xmm0
	xor	%eax, %eax
1:
	movsd	%xmm0, (%rsi,%rax)
	add	$8, %rax
	cmp	$40, %rax
	jl	1b
	/* fall through */

.Lnext:
	add	$1, %r10
	cmp	%rdi, %r10
	jl	.Lloop
	add	$288, %rsp
	ret
	.size	spark_riemann, .-spark_riemann

	.section .note.GNU-stack,"",@progbits
