/* call-id: 328271 */
/* G = (A*B) * (C*D)
 *
 * mm3(long ni, long nj, long nk, long nl, long nm,
 *     double *E, const double *A, const double *B, double *F,
 *     const double *C, const double *D, double *G)
 *
 *   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
 *   16(%rbp)=A  24(%rbp)=B  32(%rbp)=F  40(%rbp)=C  48(%rbp)=D  56(%rbp)=G
 *
 * Done as three generic row-major GEMMs (Out = L * R, Out overwritten):
 *   1) E = A*B   m=ni k=nk n=nj
 *   2) F = C*D   m=nj k=nm n=nl
 *   3) G = E*F   m=ni k=nj n=nl
 *
 * Kernel: 4 rows of L x 4 columns (one ymm) of R at a time.
 *   Out[i+r][j..j+3] = sum_p L[i+r][p] * R[p][j..j+3]
 * The last column block is handled with vmaskmovpd, the last (partial)
 * row block by clamping the row indices to m-1 (the duplicated rows
 * recompute and re-store identical values, which is harmless).
 * Only SSE2/AVX/AVX2 instructions are used (no FMA, no AVX-512).
 */

	.set	L_BASE, 0
	.set	R_BASE, 8
	.set	O_BASE, 16
	.set	M_V,   24
	.set	K_V,   32
	.set	N_V,   40
	.set	LSTR,  48
	.set	NSTR,  56
	.set	LP0,   64
	.set	OP0,   96
	.set	IV,    128
	.set	JV,    136
	.set	TCNT,  144
	.set	TASK,  160

/* build L row pointer / Out row pointer for row min(i+idx, m-1)
 *   in: %r13 = i, %r12 = m-1 ; out: LP0+slot, OP0+slot
 *   clobbers %rax, %rcx
 */
	.macro	MKROW idx, slot
	leaq	\idx(%r13), %rax
	cmpq	%r12, %rax
	cmovgq	%r12, %rax
	movq	%rax, %rcx
	imulq	LSTR(%rsp), %rax
	addq	L_BASE(%rsp), %rax
	movq	%rax, LP0+\slot(%rsp)
	imulq	NSTR(%rsp), %rcx
	addq	O_BASE(%rsp), %rcx
	movq	%rcx, OP0+\slot(%rsp)
	.endm

	.text
	.globl	mm3
	.type	mm3, @function
mm3:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$448, %rsp
	andq	$-32, %rsp

/* ---- build the three task descriptors ------------------------------ */
	/* task 0 : L=A R=B O=E  m=ni k=nk n=nj */
	movq	16(%rbp), %r10		/* A */
	movq	24(%rbp), %r11		/* B */
	movq	%r10, TASK+0(%rsp)
	movq	%r11, TASK+8(%rsp)
	movq	%r9,  TASK+16(%rsp)	/* E */
	movq	%rdi, TASK+24(%rsp)	/* ni */
	movq	%rdx, TASK+32(%rsp)	/* nk */
	movq	%rsi, TASK+40(%rsp)	/* nj */

	/* task 1 : L=C R=D O=F  m=nj k=nm n=nl */
	movq	40(%rbp), %r10		/* C */
	movq	48(%rbp), %r11		/* D */
	movq	32(%rbp), %rax		/* F */
	movq	%r10, TASK+48(%rsp)
	movq	%r11, TASK+56(%rsp)
	movq	%rax, TASK+64(%rsp)
	movq	%rsi, TASK+72(%rsp)	/* nj */
	movq	%r8,  TASK+80(%rsp)	/* nm */
	movq	%rcx, TASK+88(%rsp)	/* nl */

	/* task 2 : L=E R=F O=G  m=ni k=nj n=nl */
	movq	56(%rbp), %r10		/* G */
	movq	%r9,  TASK+96(%rsp)	/* E */
	movq	%rax, TASK+104(%rsp)	/* F */
	movq	%r10, TASK+112(%rsp)	/* G */
	movq	%rdi, TASK+120(%rsp)	/* ni */
	movq	%rsi, TASK+128(%rsp)	/* nj */
	movq	%rcx, TASK+136(%rsp)	/* nl */

	movq	$0, TCNT(%rsp)

/* ==================== task loop ===================================== */
.Ltask_loop:
	movq	TCNT(%rsp), %rax
	imulq	$48, %rax, %rax
	leaq	TASK(%rsp), %rcx
	addq	%rax, %rcx

	movq	0(%rcx), %rax
	movq	%rax, L_BASE(%rsp)
	movq	8(%rcx), %rax
	movq	%rax, R_BASE(%rsp)
	movq	16(%rcx), %rax
	movq	%rax, O_BASE(%rsp)
	movq	24(%rcx), %rax
	movq	%rax, M_V(%rsp)
	movq	32(%rcx), %rax
	movq	%rax, K_V(%rsp)
	movq	40(%rcx), %rax
	movq	%rax, N_V(%rsp)

	movq	K_V(%rsp), %rax
	shlq	$3, %rax
	movq	%rax, LSTR(%rsp)	/* k*8 */
	movq	N_V(%rsp), %rax
	shlq	$3, %rax
	movq	%rax, NSTR(%rsp)	/* n*8 */

	movq	$0, IV(%rsp)

/* ---------------- row block loop (4 rows) --------------------------- */
.Li_loop:
	movq	M_V(%rsp), %r12
	decq	%r12			/* m-1 */
	movq	IV(%rsp), %r13		/* i   */

	MKROW	0, 0
	MKROW	1, 8
	MKROW	2, 16
	MKROW	3, 24

	movq	$0, JV(%rsp)

/* ---------------- column block loop (4 doubles) --------------------- */
.Lj_loop:
	movq	N_V(%rsp), %rax
	subq	JV(%rsp), %rax		/* remaining columns */
	cmpq	$4, %rax
	jl	.Lj_partial

/* ---- full 4-wide block -------------------------------------------- */
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	movq	JV(%rsp), %rsi
	shlq	$3, %rsi
	addq	R_BASE(%rsp), %rsi	/* &R[0][j] */
	movq	LP0+0(%rsp), %r8
	movq	LP0+8(%rsp), %r9
	movq	LP0+16(%rsp), %r10
	movq	LP0+24(%rsp), %r11
	movq	NSTR(%rsp), %r14
	movq	K_V(%rsp), %rdi

.Lp_full:
	vmovupd	(%rsi), %ymm4
	vbroadcastsd	(%r8), %ymm5
	vbroadcastsd	(%r9), %ymm6
	vbroadcastsd	(%r10), %ymm7
	vbroadcastsd	(%r11), %ymm8
	vmulpd	%ymm4, %ymm5, %ymm5
	vmulpd	%ymm4, %ymm6, %ymm6
	vmulpd	%ymm4, %ymm7, %ymm7
	vmulpd	%ymm4, %ymm8, %ymm8
	vaddpd	%ymm5, %ymm0, %ymm0
	vaddpd	%ymm6, %ymm1, %ymm1
	vaddpd	%ymm7, %ymm2, %ymm2
	vaddpd	%ymm8, %ymm3, %ymm3
	addq	$8, %r8
	addq	$8, %r9
	addq	$8, %r10
	addq	$8, %r11
	addq	%r14, %rsi
	decq	%rdi
	jnz	.Lp_full

	movq	JV(%rsp), %rax
	shlq	$3, %rax
	movq	OP0+0(%rsp), %rbx
	vmovupd	%ymm0, (%rbx,%rax)
	movq	OP0+8(%rsp), %rbx
	vmovupd	%ymm1, (%rbx,%rax)
	movq	OP0+16(%rsp), %rbx
	vmovupd	%ymm2, (%rbx,%rax)
	movq	OP0+24(%rsp), %rbx
	vmovupd	%ymm3, (%rbx,%rax)
	jmp	.Lj_next

/* ---- partial block : masked -------------------------------------- */
.Lj_partial:
	/* %rax = rem (1..3) ; mask = masktab[(4-rem)*8] */
	movq	$4, %rdx
	subq	%rax, %rdx
	shlq	$3, %rdx
	leaq	.Lmasktab(%rip), %rcx
	vmovupd	(%rcx,%rdx), %ymm15

	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	movq	JV(%rsp), %rsi
	shlq	$3, %rsi
	addq	R_BASE(%rsp), %rsi
	movq	LP0+0(%rsp), %r8
	movq	LP0+8(%rsp), %r9
	movq	LP0+16(%rsp), %r10
	movq	LP0+24(%rsp), %r11
	movq	NSTR(%rsp), %r14
	movq	K_V(%rsp), %rdi

.Lp_mask:
	vmaskmovpd	(%rsi), %ymm15, %ymm4
	vbroadcastsd	(%r8), %ymm5
	vbroadcastsd	(%r9), %ymm6
	vbroadcastsd	(%r10), %ymm7
	vbroadcastsd	(%r11), %ymm8
	vmulpd	%ymm4, %ymm5, %ymm5
	vmulpd	%ymm4, %ymm6, %ymm6
	vmulpd	%ymm4, %ymm7, %ymm7
	vmulpd	%ymm4, %ymm8, %ymm8
	vaddpd	%ymm5, %ymm0, %ymm0
	vaddpd	%ymm6, %ymm1, %ymm1
	vaddpd	%ymm7, %ymm2, %ymm2
	vaddpd	%ymm8, %ymm3, %ymm3
	addq	$8, %r8
	addq	$8, %r9
	addq	$8, %r10
	addq	$8, %r11
	addq	%r14, %rsi
	decq	%rdi
	jnz	.Lp_mask

	movq	JV(%rsp), %rax
	shlq	$3, %rax
	movq	OP0+0(%rsp), %rbx
	addq	%rax, %rbx
	vmaskmovpd	%ymm0, %ymm15, (%rbx)
	movq	OP0+8(%rsp), %rbx
	addq	%rax, %rbx
	vmaskmovpd	%ymm1, %ymm15, (%rbx)
	movq	OP0+16(%rsp), %rbx
	addq	%rax, %rbx
	vmaskmovpd	%ymm2, %ymm15, (%rbx)
	movq	OP0+24(%rsp), %rbx
	addq	%rax, %rbx
	vmaskmovpd	%ymm3, %ymm15, (%rbx)

.Lj_next:
	addq	$4, JV(%rsp)
	movq	JV(%rsp), %rax
	cmpq	N_V(%rsp), %rax
	jl	.Lj_loop

	addq	$4, IV(%rsp)
	movq	IV(%rsp), %rax
	cmpq	M_V(%rsp), %rax
	jl	.Li_loop

	addq	$1, TCNT(%rsp)
	movq	TCNT(%rsp), %rax
	cmpq	$3, %rax
	jl	.Ltask_loop

/* ---------------- epilogue ----------------------------------------- */
	vzeroupper
	movq	-8(%rbp),  %rbx
	movq	-16(%rbp), %r12
	movq	-24(%rbp), %r13
	movq	-32(%rbp), %r14
	movq	-40(%rbp), %r15
	movq	%rbp, %rsp
	popq	%rbp
	ret
	.size	mm3, .-mm3

	.section	.rodata
	.align	32
.Lmasktab:
	.quad	-1, -1, -1, -1
	.quad	0, 0, 0, 0

	.section	.note.GNU-stack,"",@progbits
