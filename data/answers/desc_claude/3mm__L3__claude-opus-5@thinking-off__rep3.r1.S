/* mm3: G = (A*B) * (C*D)
 *
 *   E = A(ni x nk) * B(nk x nj)      -> E is ni x nj
 *   F = C(nj x nm) * D(nm x nl)      -> F is nj x nl
 *   G = E(ni x nj) * F(nj x nl)      -> G is ni x nl
 *
 * x86-64 System V, AT&T syntax, SSE2/AVX/AVX2 only (no AVX-512).
 */

	.text
	.globl	mm3
	.type	mm3, @function

/* ------------------------------------------------------------------
 * MM  TAG, OUT, M, K, N, LEFT, RIGHT
 *
 *   OUT(M x N) = LEFT(M x K) * RIGHT(K x N)
 *
 * TAG is a unique identifier used to build local label names.
 * The other six operands are memory operands (stack slots) usable
 * as the source of `movq ..., %reg`.
 *
 * Loop order is i-k-j so that the innermost loop streams contiguously
 * over a row of RIGHT and a row of OUT.  The inner loop is unrolled
 * 16 doubles wide using 256-bit AVX registers; scalar code handles the
 * remainder.  Only mulpd/addpd are used (no FMA required).
 *
 * Clobbers: rax rbx rcx rdx rsi rdi r8 r9 r10 r11 r12 r13 r14 r15,
 *           ymm0-ymm6.
 * ------------------------------------------------------------------ */
.macro MM TAG, OUT, M, K, N, LEFT, RIGHT
	movq	\M, %r12		/* rows remaining in OUT            */
	testq	%r12, %r12
	jle	\TAG\()_done

	movq	\OUT,   %r8		/* current OUT row                  */
	movq	\LEFT,  %r9		/* current LEFT row                 */
	movq	\RIGHT, %r10		/* RIGHT base (row 0)               */

	movq	\N, %r13		/* N                                */
	movq	%r13, %r14
	shlq	$3, %r14		/* r14 = N*8 = OUT/RIGHT row stride */
	movq	\K, %r15		/* K                                */
	movq	%r15, %rbx
	shlq	$3, %rbx		/* rbx = K*8 = LEFT row stride      */

\TAG\()_irow:
	/* ======================= row loop (i) ======================= */

	/* ---- OUT row <- 0 ---- */
	vxorpd	%xmm0, %xmm0, %xmm0
	xorq	%rax, %rax
	movq	%r13, %rcx
	andq	$-4, %rcx		/* rcx = N & ~3                     */
	jz	\TAG\()_z2
\TAG\()_z1:
	vmovupd	%ymm0, (%r8,%rax,8)
	addq	$4, %rax
	cmpq	%rcx, %rax
	jb	\TAG\()_z1
\TAG\()_z2:
	cmpq	%r13, %rax
	jae	\TAG\()_zdone
\TAG\()_z3:
	vmovsd	%xmm0, (%r8,%rax,8)
	incq	%rax
	cmpq	%r13, %rax
	jb	\TAG\()_z3
\TAG\()_zdone:

	/* ---- accumulate over k ---- */
	testq	%r15, %r15
	jle	\TAG\()_nextrow
	movq	%r10, %r11		/* r11 = &RIGHT[k][0]               */
	xorq	%rdi, %rdi		/* k = 0                            */

\TAG\()_kloop:
	/* ------------------- k loop ------------------- */
	vbroadcastsd (%r9,%rdi,8), %ymm1	/* ymm1 = LEFT[i][k]        */
	vmovapd	%ymm1, %ymm2			/* xmm2 = scalar copy too   */

	xorq	%rax, %rax			/* j = 0                    */

	/* ---- 16-wide unrolled body ---- */
	movq	%r13, %rcx
	andq	$-16, %rcx
	jz	\TAG\()_w4
\TAG\()_w16:
	vmulpd	   (%r11,%rax,8), %ymm1, %ymm3
	vmulpd	 32(%r11,%rax,8), %ymm1, %ymm4
	vmulpd	 64(%r11,%rax,8), %ymm1, %ymm5
	vmulpd	 96(%r11,%rax,8), %ymm1, %ymm6
	vaddpd	   (%r8,%rax,8),  %ymm3, %ymm3
	vaddpd	 32(%r8,%rax,8),  %ymm4, %ymm4
	vaddpd	 64(%r8,%rax,8),  %ymm5, %ymm5
	vaddpd	 96(%r8,%rax,8),  %ymm6, %ymm6
	vmovupd	%ymm3,   (%r8,%rax,8)
	vmovupd	%ymm4, 32(%r8,%rax,8)
	vmovupd	%ymm5, 64(%r8,%rax,8)
	vmovupd	%ymm6, 96(%r8,%rax,8)
	addq	$16, %rax
	cmpq	%rcx, %rax
	jb	\TAG\()_w16

\TAG\()_w4:
	/* ---- 4-wide body ---- */
	movq	%r13, %rcx
	andq	$-4, %rcx
	cmpq	%rcx, %rax
	jae	\TAG\()_tail
\TAG\()_w4l:
	vmulpd	(%r11,%rax,8), %ymm1, %ymm3
	vaddpd	(%r8,%rax,8),  %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%rax,8)
	addq	$4, %rax
	cmpq	%rcx, %rax
	jb	\TAG\()_w4l

\TAG\()_tail:
	/* ---- scalar tail ---- */
	cmpq	%r13, %rax
	jae	\TAG\()_knext
\TAG\()_taill:
	vmovsd	(%r11,%rax,8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	(%r8,%rax,8),  %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%rax,8)
	incq	%rax
	cmpq	%r13, %rax
	jb	\TAG\()_taill

\TAG\()_knext:
	addq	%r14, %r11		/* next row of RIGHT                */
	incq	%rdi
	cmpq	%r15, %rdi
	jb	\TAG\()_kloop

\TAG\()_nextrow:
	addq	%r14, %r8		/* OUT  += N                        */
	addq	%rbx, %r9		/* LEFT += K                        */
	decq	%r12
	jnz	\TAG\()_irow

\TAG\()_done:
.endm


mm3:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$72, %rsp

/* ---- incoming arguments --------------------------------------------
 *   rdi = ni        rsi = nj        rdx = nk
 *   rcx = nl        r8  = nm        r9  = E
 *   16(%rbp) = A        24(%rbp) = B        32(%rbp) = F
 *   40(%rbp) = C        48(%rbp) = D        56(%rbp) = G
 * ------------------------------------------------------------------ */

	movq	%rdi, -56(%rbp)		/* ni */
	movq	%rsi, -64(%rbp)		/* nj */
	movq	%rdx, -72(%rbp)		/* nk */
	movq	%rcx, -80(%rbp)		/* nl */
	movq	%r8,  -88(%rbp)		/* nm */
	movq	%r9,  -96(%rbp)		/* E  */

	movq	16(%rbp), %rax
	movq	%rax, -104(%rbp)	/* A */
	movq	24(%rbp), %rax
	movq	%rax, -112(%rbp)	/* B */
	movq	32(%rbp), %rax
	movq	%rax, -120(%rbp)	/* F */

/* E (ni x nj) = A (ni x nk) * B (nk x nj) */
	MM	MMAB, -96(%rbp),  -56(%rbp), -72(%rbp), -64(%rbp), -104(%rbp), -112(%rbp)

/* F (nj x nl) = C (nj x nm) * D (nm x nl) */
	MM	MMCD, -120(%rbp), -64(%rbp), -88(%rbp), -80(%rbp), 40(%rbp),   48(%rbp)

/* G (ni x nl) = E (ni x nj) * F (nj x nl) */
	MM	MMEF, 56(%rbp),   -56(%rbp), -64(%rbp), -80(%rbp), -96(%rbp),  -120(%rbp)

	vzeroupper
	addq	$72, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	mm3, .-mm3
	.section	.note.GNU-stack,"",@progbits
