	.text
	.globl spark_faceflux

// spark_faceflux(long n, const double *q, const long *shock, long hybrid,
//                double tiny, double smalldens, double smallpres, double cvisc, double *flux)

spark_faceflux:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$264, %rsp

	movq	%rdi, %r12            // n
	movq	%rsi, %r13            // q
	movq	%rdx, %r14            // shock
	movq	%rcx, %r15            // hybrid
	movsd	%xmm0, 168(%rsp)      // tiny
	movsd	%xmm1, 176(%rsp)      // smalldens
	movsd	%xmm2, 184(%rsp)      // smallpres
	movsd	%xmm3, 192(%rsp)      // cvisc
	movq	%r8, 200(%rsp)        // flux

	// Initialize prevp with q(-1) values (offset 21*8 = 168)
	leaq	168(%r13), %rax
	movapd	(%rax), %xmm0
	movapd	16(%rax), %xmm1
	movapd	32(%rax), %xmm2
	movapd	%xmm0, 0(%rsp)
	movapd	%xmm1, 16(%rsp)
	movapd	%xmm2, 32(%rsp)

	movq	$-1, %rbx             // c = -1

.Lmain_loop:
	// === flattening(q, c) ===
	movq	%r13, %rsi
	movq	%rbx, %rdi
	call	flattening
	movsd	%xmm0, 208(%rsp)      // save f

	// === reconstruct(q, c, f, smalldens, smallpres, qm, qp) ===
	movq	%r13, %rdi
	movq	%rbx, %rsi
	movsd	208(%rsp), %xmm0
	movsd	176(%rsp), %xmm1
	movsd	184(%rsp), %xmm2
	leaq	112(%rsp), %rdx       // qm
	leaq	56(%rsp), %rcx        // qp
	call	reconstruct

	// Check if c >= 0
	cmpq	$0, %rbx
	jl	.Lskip_riemann

	// === riemann(prevp, qm, hybrid && (shock[c] || shock[c+1]), tiny, F) ===
	movq	%rsp, %rdi
	leaq	112(%rsp), %rsi
	movq	%r14, %rax
	movq	(%rax,%rbx,8), %rcx   // shock[c]
	movq	8(%rax,%rbx,8), %rdx   // shock[c+1]
	orq	%rcx, %rdx
	andq	%r15, %rdx
	movq	%rdx, %rdx
	movsd	168(%rsp), %xmm0
	movq	200(%rsp), %rax
	imulq	$40, %rbx, %rcx
	addq	%rcx, %rax
	movq	%rax, %rcx
	call	riemann

	// === Add artificial viscosity ===
	movq	%r13, %rax
	leaq	3(%rbx), %rdx
	imulq	$56, %rdx, %rdx
	addq	%rdx, %rax            // a = &Q(c-1,0)
	movq	%r13, %rsi
	leaq	4(%rbx), %rdx
	imulq	$56, %rdx, %rdx
	addq	%rdx, %rsi            // b = &Q(c,0)

	movsd	8(%rax), %xmm0        // a[VELX]
	movsd	8(%rsi), %xmm1        // b[VELX]
	subsd	%xmm1, %xmm0
	movsd	%xmm0, 216(%rsp)      // d

	pxor	%xmm1, %xmm1
	maxsd	%xmm0, %xmm1
	mulsd	192(%rsp), %xmm1
	movsd	%xmm1, 224(%rsp)      // avisc

	// ea
	movsd	(%rax), %xmm2
	movsd	8(%rax), %xmm3
	mulsd	%xmm3, %xmm3
	movsd	16(%rax), %xmm4
	mulsd	%xmm4, %xmm4
	addsd	%xmm4, %xmm3
	movsd	24(%rax), %xmm4
	mulsd	%xmm4, %xmm4
	addsd	%xmm4, %xmm3
	mulsd	.Lp5(%rip), %xmm3
	mulsd	%xmm2, %xmm3
	movsd	48(%rax), %xmm4
	addsd	%xmm4, %xmm3
	movsd	%xmm3, 232(%rsp)

	// eb
	movsd	(%rsi), %xmm2
	movsd	8(%rsi), %xmm3
	mulsd	%xmm3, %xmm3
	movsd	16(%rsi), %xmm4
	mulsd	%xmm4, %xmm4
	addsd	%xmm4, %xmm3
	movsd	24(%rsi), %xmm4
	mulsd	%xmm4, %xmm4
	addsd	%xmm4, %xmm3
	mulsd	.Lp5(%rip), %xmm3
	mulsd	%xmm2, %xmm3
	movsd	48(%rsi), %xmm4
	addsd	%xmm4, %xmm3
	movsd	%xmm3, 240(%rsp)

	// Apply viscous to F[0..4]
	movq	200(%rsp), %rax
	imulq	$40, %rbx, %rcx
	addq	%rcx, %rax
	movsd	224(%rsp), %xmm5

	// F[0] += avisc*(a[DENS]-b[DENS])
	movsd	(%rax), %xmm0
	movsd	(%rsi), %xmm1
	movsd	(%rax), %xmm2
	subsd	%xmm1, %xmm2
	mulsd	%xmm5, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, (%rax)

	// F[1] += avisc*(a[DENS]*a[VELX]-b[DENS]*b[VELX])
	movsd	(%rax), %xmm0
	movsd	8(%rax), %xmm1
	movsd	(%rsi), %xmm2
	mulsd	8(%rsi), %xmm2
	movsd	(%rax), %xmm3
	mulsd	8(%rax), %xmm3
	subsd	%xmm2, %xmm3
	mulsd	%xmm5, %xmm3
	addsd	%xmm3, %xmm1
	movsd	%xmm1, 8(%rax)

	// F[2] += avisc*(a[DENS]*a[VELY]-b[DENS]*b[VELY])
	movsd	16(%rax), %xmm0
	movsd	(%rsi), %xmm1
	mulsd	16(%rsi), %xmm1
	movsd	(%rax), %xmm2
	mulsd	16(%rax), %xmm2
	subsd	%xmm1, %xmm2
	mulsd	%xmm5, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, 16(%rax)

	// F[3] += avisc*(a[DENS]*a[VELZ]-b[DENS]*b[VELZ])
	movsd	24(%rax), %xmm0
	movsd	(%rsi), %xmm1
	mulsd	24(%rsi), %xmm1
	movsd	(%rax), %xmm2
	mulsd	24(%rax), %xmm2
	subsd	%xmm1, %xmm2
	mulsd	%xmm5, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, 24(%rax)

	// F[4] += avisc*(ea-eb)
	movsd	232(%rsp), %xmm0
	movsd	240(%rsp), %xmm1
	subsd	%xmm1, %xmm0
	mulsd	%xmm5, %xmm0
	movsd	32(%rax), %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, 32(%rax)

.Lskip_riemann:
	// Copy qp (56..112) to prevp (0..56)
	movapd	56(%rsp), %xmm0
	movapd	72(%rsp), %xmm1
	movapd	88(%rsp), %xmm2
	movapd	%xmm0, 0(%rsp)
	movapd	%xmm1, 16(%rsp)
	movapd	%xmm2, 32(%rsp)

	incq	%rbx
	cmpq	%r12, %rbx
	jle	.Lmain_loop

	addq	$264, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

// ============================================================
// flattening(const double *q, long i) -> double f
// rdi = q, rsi = i
// ============================================================
flattening:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	subq	$24, %rsp

	movq	%rdi, %r12            // q
	movq	%rsi, %rbx            // i
	movsd	.Lone(%rip), %xmm0
	movsd	%xmm0, -8(%rbp)       // m = 1.0

	leaq	-1(%rbx), %r13        // ii = i-1

.Lflatt_loop:
	// dp = Q(ii+1,PRES) - Q(ii-1,PRES)
	leaq	5(%r13), %rax
	imulq	$56, %rax, %rax
	addq	%r12, %rax
	addq	$32, %rax
	movsd	(%rax), %xmm1         // Q(ii+1,PRES)

	leaq	-5(%r13), %rcx
	imulq	$56, %rcx, %rcx
	addq	%r12, %rcx
	addq	$32, %rcx
	movsd	(%rcx), %xmm2         // Q(ii-1,PRES)
	subsd	%xmm2, %xmm1          // dp

	// dp2 = Q(ii+2,PRES) - Q(ii-2,PRES)
	leaq	6(%r13), %rax
	imulq	$56, %rax, %rax
	addq	%r12, %rax
	addq	$32, %rax
	movsd	(%rax), %xmm3

	leaq	-6(%r13), %rcx
	imulq	$56, %rcx, %rcx
	addq	%r12, %rcx
	addq	$32, %rcx
	movsd	(%rcx), %xmm4
	subsd	%xmm4, %xmm3          // dp2

	// ad = |dp|
	movapd	%xmm1, %xmm0
	andpd	.Labsmask(%rip), %xmm0

	// ad2 = |dp2|
	movapd	%xmm3, %xmm5
	andpd	.Labsmask(%rip), %xmm5

	// beta = ad / max(ad2, 1e-99)
	movsd	.Ltiny99(%rip), %xmm6
	maxsd	%xmm6, %xmm5
	divsd	%xmm5, %xmm0          // beta in xmm0

	// z = ad / (Q(ii,GAMC)*Q(ii,PRES))
	leaq	(%r12,%r13,8), %rax
	imulq	$7, %r13, %rcx
	imulq	$8, %rcx, %rcx
	addq	%rcx, %rax
	movsd	40(%rax), %xmm5       // GAMC
	movsd	32(%rax), %xmm6       // PRES
	mulsd	%xmm6, %xmm5
	divsd	%xmm5, %xmm0          // z = ad / (gamc*pres)

	// Save z for later
	movsd	%xmm0, -16(%rbp)

	// f = (0.85 - beta) / 0.1
	movapd	%xmm0, %xmm7          // z (not beta)
	movsd	.Lp85(%rip), %xmm6
	subsd	%xmm1, %xmm6          // placeholder, will recompute
	// Recompute beta properly
	movapd	%xmm1, %xmm2
	andpd	.Labsmask(%rip), %xmm2
	movapd	%xmm3, %xmm5
	andpd	.Labsmask(%rip), %xmm5
	movsd	.Ltiny99(%rip), %xmm6
	maxsd	%xmm6, %xmm5
	divsd	%xmm5, %xmm2          // beta
	movsd	.Lp85(%rip), %xmm6
	subsd	%xmm2, %xmm6
	mulsd	.Lten(%rip), %xmm6    // f = (0.85-beta)*10

	// Clamp f to [0,1]
	pxor	%xmm7, %xmm7
	maxsd	%xmm7, %xmm6
	movsd	.Lone(%rip), %xmm7
	minsd	%xmm7, %xmm6          // f in xmm6

	// Check Q(ii+1,VELX) < Q(ii-1,VELX)
	leaq	5(%r13), %rax
	imulq	$56, %rax, %rax
	addq	%r12, %rax
	addq	$8, %rax
	movsd	(%rax), %xmm1

	leaq	-5(%r13), %rcx
	imulq	$56, %rcx, %rcx
	addq	%r12, %rcx
	addq	$8, %rcx
	movsd	(%rcx), %xmm2

	ucomisd	%xmm2, %xmm1
	jae	.Lflatt_else

	// fz = (0.75 - z) / 0.5
	movsd	-16(%rbp), %xmm0      // z
	movsd	.Lp75(%rip), %xmm5
	subsd	%xmm0, %xmm5
	mulsd	.Ltwo(%rip), %xmm5
	pxor	%xmm0, %xmm0
	maxsd	%xmm0, %xmm5
	movsd	.Lone(%rip), %xmm0
	minsd	%xmm0, %xmm5
	maxsd	%xmm5, %xmm6
	jmp	.Lflatt_end_if

.Lflatt_else:
	movsd	.Lone(%rip), %xmm6

.Lflatt_end_if:
	// m = min(m, f)
	movsd	-8(%rbp), %xmm0
	minsd	%xmm6, %xmm0
	movsd	%xmm0, -8(%rbp)

	incq	%r13
	leaq	1(%rbx), %rax
	cmpq	%rax, %r13
	jle	.Lflatt_loop

	movsd	-8(%rbp), %xmm0
	addq	$24, %rsp
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

// ============================================================
// reconstruct(q, i, f, smalldens, smallpres, qm, qp)
// rdi=q, rsi=i, xmm0=f, xmm1=smalldens, xmm2=smallpres
// rdx=qm, rcx=qp
// ============================================================
reconstruct:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$136, %rsp

	movq	%rdi, %r12            // q
	movq	%rsi, %r13            // i
	movsd	%xmm0, -8(%rbp)       // f
	movsd	%xmm1, -16(%rbp)      // smalldens
	movsd	%xmm2, -24(%rbp)      // smallpres
	movq	%rdx, %r14            // qm
	movq	%rcx, %r15            // qp

	movq	$0, %rbx              // v

.Lrecon_loop:
	// Load s0..s4
	leaq	-2(%r13), %rax
	imulq	$56, %rax, %rax
	addq	%r12, %rax
	movsd	(%rax,%rbx,8), %xmm0  // s0

	leaq	-1(%r13), %rax
	imulq	$56, %rax, %rax
	addq	%r12, %rax
	movsd	(%rax,%rbx,8), %xmm1  // s1

	imulq	$56, %r13, %rax
	addq	%r12, %rax
	movsd	(%rax,%rbx,8), %xmm2  // s2

	leaq	1(%r13), %rax
	imulq	$56, %rax, %rax
	addq	%r12, %rax
	movsd	(%rax,%rbx,8), %xmm3  // s3

	leaq	2(%r13), %rax
	imulq	$56, %rax, %rax
	addq	%r12, %rax
	movsd	(%rax,%rbx,8), %xmm4  // s4

	// Store to stack
	movsd	%xmm0, 0(%rsp)
	movsd	%xmm1, 8(%rsp)
	movsd	%xmm2, 16(%rsp)
	movsd	%xmm3, 24(%rsp)
	movsd	%xmm4, 32(%rsp)

	// Compute b1
	movapd	%xmm0, %xmm5
	movapd	%xmm1, %xmm6
	addsd	%xmm1, %xmm6
	subsd	%xmm6, %xmm5
	addsd	%xmm2, %xmm5          // t
	movapd	%xmm5, %xmm6
	mulsd	%xmm5, %xmm6          // t^2
	mulsd	.Lb1coef(%rip), %xmm6

	movapd	%xmm0, %xmm5
	movapd	%xmm1, %xmm7
	addsd	%xmm1, %xmm7
	addsd	%xmm1, %xmm7
	addsd	%xmm1, %xmm7          // 4*s1
	subsd	%xmm7, %xmm5
	movapd	%xmm2, %xmm7
	addsd	%xmm2, %xmm7
	addsd	%xmm2, %xmm7          // 3*s2
	addsd	%xmm7, %xmm5          // u
	mulsd	%xmm5, %xmm5
	mulsd	.Lq25(%rip), %xmm5
	addsd	%xmm6, %xmm5          // b1
	movsd	%xmm5, 40(%rsp)

	// Compute b2
	movapd	%xmm1, %xmm5
	movapd	%xmm2, %xmm6
	addsd	%xmm2, %xmm6
	subsd	%xmm6, %xmm5
	addsd	%xmm3, %xmm5          // t
	movapd	%xmm5, %xmm6
	mulsd	%xmm5, %xmm6
	mulsd	.Lb1coef(%rip), %xmm6
	movapd	%xmm1, %xmm5
	subsd	%xmm3, %xmm5          // u = s1-s3
	mulsd	%xmm5, %xmm5
	mulsd	.Lq25(%rip), %xmm5
	addsd	%xmm6, %xmm5          // b2
	movsd	%xmm5, 48(%rsp)

	// Compute b3
	movapd	%xmm2, %xmm5
	movapd	%xmm3, %xmm6
	addsd	%xmm3, %xmm6
	subsd	%xmm6, %xmm5
	addsd	%xmm4, %xmm5          // t
	movapd	%xmm5, %xmm6
	mulsd	%xmm5, %xmm6
	mulsd	.Lb1coef(%rip), %xmm6
	movapd	%xmm2, %xmm5
	addsd	%xmm2, %xmm5
	addsd	%xmm2, %xmm5          // 3*s2
	movapd	%xmm3, %xmm7
	addsd	%xmm3, %xmm7
	addsd	%xmm3, %xmm7
	addsd	%xmm3, %xmm7          // 4*s3
	subsd	%xmm7, %xmm5
	addsd	%xmm4, %xmm5          // u
	mulsd	%xmm5, %xmm5
	mulsd	.Lq25(%rip), %xmm5
	addsd	%xmm6, %xmm5          // b3
	movsd	%xmm5, 56(%rsp)

	// tau = |b1-b3|
	movsd	40(%rsp), %xmm0
	movsd	56(%rsp), %xmm1
	subsd	%xmm1, %xmm0
	andpd	.Labsmask(%rip), %xmm0
	movsd	%xmm0, 64(%rsp)

	// Update b1,b2,b3
	movsd	.Ltiny36(%rip), %xmm1
	movsd	40(%rsp), %xmm2
	addsd	%xmm1, %xmm2
	movsd	64(%rsp), %xmm3
	divsd	%xmm2, %xmm3
	movsd	.Lone(%rip), %xmm2
	addsd	%xmm3, %xmm2
	movsd	%xmm2, 40(%rsp)

	movsd	48(%rsp), %xmm2
	addsd	%xmm1, %xmm2
	movsd	64(%rsp), %xmm3
	divsd	%xmm2, %xmm3
	movsd	.Lone(%rip), %xmm2
	addsd	%xmm3, %xmm2
	movsd	%xmm2, 48(%rsp)

	movsd	56(%rsp), %xmm2
	addsd	%xmm1, %xmm2
	movsd	64(%rsp), %xmm3
	divsd	%xmm2, %xmm3
	movsd	.Lone(%rip), %xmm2
	addsd	%xmm3, %xmm2
	movsd	%xmm2, 56(%rsp)

	// a1=0.1*b1, a2=0.6*b2, a3=0.3*b3
	movsd	40(%rsp), %xmm0
	mulsd	.Lp1(%rip), %xmm0
	movsd	48(%rsp), %xmm1
	mulsd	.Lp6(%rip), %xmm1
	movsd	56(%rsp), %xmm2
	mulsd	.Lp3(%rip), %xmm2

	movapd	%xmm0, %xmm3
	addsd	%xmm1, %xmm3
	addsd	%xmm2, %xmm3
	movsd	.Lone(%rip), %xmm4
	divsd	%xmm3, %xmm4          // inv

	// up
	movsd	0(%rsp), %xmm5        // s0
	movsd	8(%rsp), %xmm6        // s1
	movsd	16(%rsp), %xmm7       // s2

	movapd	%xmm5, %xmm3
	mulsd	.Lthird(%rip), %xmm3
	movapd	%xmm6, %xmm8
	mulsd	.Lm7six(%rip), %xmm8
	addsd	%xmm8, %xmm3
	movapd	%xmm7, %xmm8
	mulsd	.L11six(%rip), %xmm8
	addsd	%xmm8, %xmm3
	mulsd	%xmm0, %xmm3

	movapd	%xmm6, %xmm8
	mulsd	.Lm1six(%rip), %xmm8
	movapd	%xmm7, %xmm9
	mulsd	.L5six(%rip), %xmm9
	addsd	%xmm9, %xmm8
	movsd	24(%rsp), %xmm9
	mulsd	.Lthird(%rip), %xmm9
	addsd	%xmm9, %xmm8
	mulsd	%xmm1, %xmm8

	movapd	%xmm7, %xmm9
	mulsd	.Lthird(%rip), %xmm9
	movsd	24(%rsp), %xmm10
	mulsd	.L5six(%rip), %xmm10
	addsd	%xmm10, %xmm9
	movsd	32(%rsp), %xmm10
	mulsd	.Lm1six(%rip), %xmm10
	addsd	%xmm10, %xmm9
	mulsd	%xmm2, %xmm9

	addsd	%xmm8, %xmm3
	addsd	%xmm9, %xmm3
	mulsd	%xmm4, %xmm3          // up_raw

	// up = f*up_raw + (1-f)*s2
	movsd	-8(%rbp), %xmm0       // f
	movapd	%xmm3, %xmm5
	mulsd	%xmm0, %xmm5
	movsd	.Lone(%rip), %xmm6
	subsd	%xmm0, %xmm6
	mulsd	%xmm7, %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, 72(%rsp)

	// um: a1=0.3*b1, a2=0.6*b2, a3=0.1*b3
	movsd	40(%rsp), %xmm0
	mulsd	.Lp3(%rip), %xmm0
	movsd	48(%rsp), %xmm1
	mulsd	.Lp6(%rip), %xmm1
	movsd	56(%rsp), %xmm2
	mulsd	.Lp1(%rip), %xmm2

	movapd	%xmm0, %xmm3
	addsd	%xmm1, %xmm3
	addsd	%xmm2, %xmm3
	movsd	.Lone(%rip), %xmm4
	divsd	%xmm3, %xmm4

	movsd	0(%rsp), %xmm5
	movsd	8(%rsp), %xmm6
	movsd	16(%rsp), %xmm7

	movapd	%xmm5, %xmm3
	mulsd	.Lm1six(%rip), %xmm3
	movapd	%xmm6, %xmm8
	mulsd	.L5six(%rip), %xmm8
	addsd	%xmm8, %xmm3
	movapd	%xmm7, %xmm8
	mulsd	.Lthird(%rip), %xmm8
	addsd	%xmm8, %xmm3
	mulsd	%xmm0, %xmm3

	movapd	%xmm6, %xmm8
	mulsd	.Lthird(%rip), %xmm8
	movapd	%xmm7, %xmm9
	mulsd	.L5six(%rip), %xmm9
	addsd	%xmm9, %xmm8
	movsd	24(%rsp), %xmm9
	mulsd	.Lm1six(%rip), %xmm9
	addsd	%xmm9, %xmm8
	mulsd	%xmm1, %xmm8

	movapd	%xmm7, %xmm9
	mulsd	.L11six(%rip), %xmm9
	movsd	24(%rsp), %xmm10
	mulsd	.Lm7six(%rip), %xmm10
	addsd	%xmm10, %xmm9
	movsd	32(%rsp), %xmm10
	mulsd	.Lthird(%rip), %xmm10
	addsd	%xmm10, %xmm9
	mulsd	%xmm2, %xmm9

	addsd	%xmm8, %xmm3
	addsd	%xmm9, %xmm3
	mulsd	%xmm4, %xmm3

	// um = f*um_raw + (1-f)*s2
	movsd	-8(%rbp), %xmm0
	movapd	%xmm3, %xmm5
	mulsd	%xmm0, %xmm5
	movsd	.Lone(%rip), %xmm6
	subsd	%xmm0, %xmm6
	mulsd	%xmm7, %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, 80(%rsp)

	// monotonicity
	movsd	72(%rsp), %xmm0
	subsd	%xmm7, %xmm0
	movsd	%xmm7, %xmm1
	subsd	80(%rsp), %xmm1
	mulsd	%xmm1, %xmm0
	pxor	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	ja	.Lskip_reset

	movsd	16(%rsp), %xmm0
	movsd	%xmm0, 72(%rsp)
	movsd	%xmm0, 80(%rsp)

.Lskip_reset:
	// Store qp[v], qm[v]
	movsd	72(%rsp), %xmm0
	movsd	80(%rsp), %xmm1
	movq	%r15, %rax
	movsd	%xmm0, (%rax,%rbx,8)
	movq	%r14, %rax
	movsd	%xmm1, (%rax,%rbx,8)

	incq	%rbx
	cmpq	$7, %rbx
	jl	.Lrecon_loop

	// clamp density and pressure
	movsd	56(%rsp), %xmm0
	movsd	-16(%rbp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, 56(%rsp)

	movsd	88(%rsp), %xmm0       // qp[4]
	movsd	-24(%rbp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, 88(%rsp)

	movsd	112(%rsp), %xmm0      // qm[0]
	movsd	-16(%rbp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, 112(%rsp)

	movsd	144(%rsp), %xmm0      // qm[4]
	movsd	-24(%rbp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, 144(%rsp)

	addq	$136, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

// ============================================================
// riemann(L, R, hll, tiny, F)
// rdi=L, rsi=R, rdx=hll, xmm0=tiny, rcx=F
// ============================================================
riemann:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$192, %rsp

	movq	%rdi, %r12            // L
	movq	%rsi, %r13            // R
	movq	%rdx, %r14            // hll
	movsd	%xmm0, -8(%rbp)       // tiny
	movq	%rcx, %r15            // F

	// Check tiny conditions
	movsd	(%r12), %xmm0        // rL
	pxor	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jbe	.Ltiny_zero
	movsd	-8(%rbp), %xmm1
	ucomisd	%xmm1, %xmm0
	jb	.Ltiny_zero

	movsd	(%r13), %xmm0        // rR
	ucomisd	-8(%rbp), %xmm0
	jb	.Ltiny_zero

	movsd	16(%r12), %xmm0      // pL
	ucomisd	-8(%rbp), %xmm0
	jb	.Ltiny_zero

	movsd	16(%r13), %xmm0      // pR
	ucomisd	-8(%rbp), %xmm0
	jb	.Ltiny_zero
	jmp	.Lnot_tiny

.Ltiny_zero:
	pxor	%xmm0, %xmm0
	movl	$5, %ecx
	movq	%r15, %rax
.Lzero_loop:
	movsd	%xmm0, (%rax)
	addq	$8, %rax
	decl	%ecx
	jnz	.Lzero_loop
	jmp	.Lriemann_done

.Lnot_tiny:
	// cL = sqrt(GAMC*pL/rL)
	movsd	40(%r12), %xmm0
	mulsd	16(%r12), %xmm0
	divsd	(%r12), %xmm0
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, 0(%rsp)        // cL

	// cR
	movsd	40(%r13), %xmm1
	mulsd	16(%r13), %xmm1
	divsd	(%r13), %xmm1
	sqrtsd	%xmm1, %xmm1
	movsd	%xmm1, 8(%rsp)        // cR

	// SL = min(uL-cL, uR-cR)
	movsd	8(%r12), %xmm2
	subsd	%xmm0, %xmm2
	movsd	8(%r13), %xmm3
	subsd	%xmm1, %xmm3
	minsd	%xmm3, %xmm2
	movsd	%xmm2, 16(%rsp)       // SL

	// SR = max(uL+cL, uR+cR)
	movsd	8(%r12), %xmm4
	addsd	%xmm0, %xmm4
	movsd	8(%r13), %xmm5
	addsd	%xmm1, %xmm5
	maxsd	%xmm5, %xmm4
	movsd	%xmm4, 24(%rsp)       // SR

	// UL[0..4]
	movsd	(%r12), %xmm0
	movsd	%xmm0, 32(%rsp)       // UL[0]
	movsd	%xmm0, %xmm1
	mulsd	8(%r12), %xmm1
	movsd	%xmm1, 40(%rsp)       // UL[1]
	movsd	(%r12), %xmm1
	mulsd	16(%r12), %xmm1
	movsd	%xmm1, 48(%rsp)       // UL[2]
	movsd	(%r12), %xmm1
	mulsd	24(%r12), %xmm1
	movsd	%xmm1, 56(%rsp)       // UL[3]

	movsd	(%r12), %xmm0
	movsd	8(%r12), %xmm1
	mulsd	%xmm1, %xmm1
	movsd	16(%r12), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	movsd	24(%r12), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	mulsd	.Lp5(%rip), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	48(%r12), %xmm2
	addsd	%xmm2, %xmm1
	movsd	%xmm1, 64(%rsp)       // UL[4]

	// UR[0..4]
	movsd	(%r13), %xmm0
	movsd	%xmm0, 72(%rsp)
	movsd	%xmm0, %xmm1
	mulsd	8(%r13), %xmm1
	movsd	%xmm1, 80(%rsp)
	movsd	(%r13), %xmm1
	mulsd	16(%r13), %xmm1
	movsd	%xmm1, 88(%rsp)
	movsd	(%r13), %xmm1
	mulsd	24(%r13), %xmm1
	movsd	%xmm1, 96(%rsp)

	movsd	(%r13), %xmm0
	movsd	8(%r13), %xmm1
	mulsd	%xmm1, %xmm1
	movsd	16(%r13), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	movsd	24(%r13), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	mulsd	.Lp5(%rip), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	48(%r13), %xmm2
	addsd	%xmm2, %xmm1
	movsd	%xmm1, 104(%rsp)

	// FL[0..4]
	movsd	(%r12), %xmm0
	mulsd	8(%r12), %xmm0
	movsd	%xmm0, 112(%rsp)      // FL[0]
	movsd	%xmm0, %xmm1
	mulsd	8(%r12), %xmm1
	movsd	16(%r12), %xmm2
	addsd	%xmm2, %xmm1
	movsd	%xmm1, 120(%rsp)      // FL[1]
	movsd	112(%rsp), %xmm1
	mulsd	16(%r12), %xmm1
	movsd	%xmm1, 128(%rsp)      // FL[2]
	movsd	112(%rsp), %xmm1
	mulsd	24(%r12), %xmm1
	movsd	%xmm1, 136(%rsp)      // FL[3]
	movsd	112(%rsp), %xmm1
	movsd	64(%rsp), %xmm2
	movsd	16(%r12), %xmm3
	addsd	%xmm3, %xmm2
	mulsd	%xmm2, %xmm1
	movsd	%xmm1, 144(%rsp)      // FL[4]

	// FR[0..4]
	movsd	(%r13), %xmm0
	mulsd	8(%r13), %xmm0
	movsd	%xmm0, 152(%rsp)      // FR[0]
	movsd	%xmm0, %xmm1
	mulsd	8(%r13), %xmm1
	movsd	16(%r13), %xmm2
	addsd	%xmm2, %xmm1
	movsd	%xmm1, 160(%rsp)      // FR[1]
	movsd	152(%rsp), %xmm1
	mulsd	16(%r13), %xmm1
	movsd	%xmm1, 168(%rsp)      // FR[2]
	movsd	152(%rsp), %xmm1
	mulsd	24(%r13), %xmm1
	movsd	%xmm1, 176(%rsp)      // FR[3]
	movsd	152(%rsp), %xmm1
	movsd	104(%rsp), %xmm2
	movsd	16(%r13), %xmm3
	addsd	%xmm3, %xmm2
	mulsd	%xmm2, %xmm1
	movsd	%xmm1, 184(%rsp)      // FR[4]

	// Check hll
	testq	%r14, %r14
	jz	.Lhll0

	// HLL solver
	movsd	16(%rsp), %xmm0      // SL
	pxor	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jbe	.Lhll_sl_not_pos
	// SL > 0: F = FL
	movl	$5, %ecx
	movq	%r15, %rax
	leaq	112(%rsp), %rsi
.Lcopy_fl:
	movsd	(%rsi), %xmm0
	movsd	%xmm0, (%rax)
	addq	$8, %rsi
	addq	$8, %rax
	decl	%ecx
	jnz	.Lcopy_fl
	jmp	.Lriemann_done

.Lhll_sl_not_pos:
	movsd	24(%rsp), %xmm0      // SR
	pxor	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jae	.Lhll_sr_not_neg
	// SR < 0: F = FR
	movl	$5, %ecx
	movq	%r15, %rax
	leaq	152(%rsp), %rsi
.Lcopy_fr:
	movsd	(%rsi), %xmm0
	movsd	%xmm0, (%rax)
	addq	$8, %rsi
	addq	$8, %rax
	decl	%ecx
	jnz	.Lcopy_fr
	jmp	.Lriemann_done

.Lhll_sr_not_neg:
	// SL <= 0 <= SR: F = (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL)
	movsd	24(%rsp), %xmm0      // SR
	movsd	16(%rsp), %xmm1      // SL
	movapd	%xmm0, %xmm2
	subsd	%xmm1, %xmm2          // SR-SL

	movl	$5, %ecx
	movq	%r15, %rax
	leaq	112(%rsp), %rsi       // FL
	leaq	152(%rsp), %rdi       // FR
	leaq	32(%rsp), %rdx        // UL
	leaq	72(%rsp), %r8         // UR
.Lhll_loop:
	movsd	(%rsi), %xmm3        // FL[i]
	movsd	(%rdi), %xmm4        // FR[i]
	movapd	%xmm0, %xmm5
	mulsd	%xmm3, %xmm5         // SR*FL
	movapd	%xmm1, %xmm6
	mulsd	%xmm4, %xmm6         // SL*FR
	subsd	%xmm6, %xmm5
	movsd	(%r8), %xmm6         // UR[i]
	movsd	(%rdx), %xmm7         // UL[i]
	subsd	%xmm7, %xmm6
	mulsd	%xmm0, %xmm6
	mulsd	%xmm1, %xmm6
	addsd	%xmm6, %xmm5
	divsd	%xmm2, %xmm5
	movsd	%xmm5, (%rax)
	addq	$8, %rsi
	addq	$8, %rdi
	addq	$8, %rdx
	addq	$8, %r8
	addq	$8, %rax
	decl	%ecx
	jnz	.Lhll_loop
	jmp	.Lriemann_done

.Lhll0:
	// Non-HLL solver
	movsd	16(%rsp), %xmm0      // SL
	pxor	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jb	.Lnonhll_sl_neg
	// SL >= 0: F = FL
	movl	$5, %ecx
	movq	%r15, %rax
	leaq	112(%rsp), %rsi
.Lcopy_fl2:
	movsd	(%rsi), %xmm0
	movsd	%xmm0, (%rax)
	addq	$8, %rsi
	addq	$8, %rax
	decl	%ecx
	jnz	.Lcopy_fl2
	jmp	.Lriemann_done

.Lnonhll_sl_neg:
	// qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL-pR) / (rR*(SR-uR) - rL*(SL-uL))
	movsd	(%r13), %xmm0        // rR
	movsd	8(%r13), %xmm1        // uR
	movsd	24(%rsp), %xmm2      // SR
	subsd	%xmm1, %xmm2          // SR-uR
	mulsd	%xmm1, %xmm0
	mulsd	%xmm2, %xmm0          // rR*uR*(SR-uR)

	movsd	(%r12), %xmm3        // rL
	movsd	8(%r12), %xmm4        // uL
	movsd	16(%rsp), %xmm5      // SL
	subsd	%xmm4, %xmm5          // SL-uL
	mulsd	%xmm4, %xmm3
	mulsd	%xmm5, %xmm3          // rL*uL*(SL-uL)

	subsd	%xmm3, %xmm0
	movsd	16(%r12), %xmm3      // pL
	movsd	16(%r13), %xmm4      // pR
	subsd	%xmm4, %xmm3
	addsd	%xmm3, %xmm0          // numerator

	movsd	(%r13), %xmm3        // rR
	mulsd	%xmm2, %xmm3          // rR*(SR-uR)
	movsd	(%r12), %xmm4        // rL
	mulsd	%xmm5, %xmm4          // rL*(SL-uL)
	subsd	%xmm4, %xmm3
	divsd	%xmm3, %xmm0          // qs
	movsd	%xmm0, -16(%rbp)

	// ps = rL*(SL-uL)*(qs-uL) + pL
	movsd	(%r12), %xmm1
	mulsd	%xmm5, %xmm1          // rL*(SL-uL)
	movapd	%xmm0, %xmm2
	subsd	%xmm4, %xmm2          // qs-uL
	mulsd	%xmm2, %xmm1
	movsd	16(%r12), %xmm2
	addsd	%xmm2, %xmm1          // ps
	movsd	%xmm1, -24(%rbp)

	// Decide branch based on qs >= 0
	pxor	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jb	.Lqs_neg

	// qs >= 0: use left state
	movsd	16(%rsp), %xmm0      // SL
	movapd	%xmm0, %xmm1          // S = SL
	movapd	%xmm0, %xmm2
	subsd	8(%r12), %xmm2        // SL-uL = nL
	movapd	%xmm0, %xmm3
	movsd	-16(%rbp), %xmm4      // qs
	subsd	%xmm4, %xmm3          // SL-qs = dL

	// US[0] = UL[0]*nL/dL
	movsd	32(%rsp), %xmm5
	mulsd	%xmm2, %xmm5
	divsd	%xmm3, %xmm5
	movsd	%xmm5, 96(%rsp)       // reuse space

	movsd	%xmm5, %xmm6
	mulsd	%xmm4, %xmm6          // US[1]
	movsd	%xmm6, 104(%rsp)

	movsd	48(%rsp), %xmm6
	mulsd	%xmm2, %xmm6
	divsd	%xmm3, %xmm6
	movsd	%xmm6, 112(%rsp)

	movsd	56(%rsp), %xmm6
	mulsd	%xmm2, %xmm6
	divsd	%xmm3, %xmm6
	movsd	%xmm6, 120(%rsp)

	movsd	64(%rsp), %xmm6
	mulsd	%xmm2, %xmm6
	divsd	%xmm3, %xmm6
	movsd	-24(%rbp), %xmm7      // ps
	mulsd	%xmm4, %xmm7
	movsd	16(%r12), %xmm8      // pL
	mulsd	8(%r12), %xmm8        // pL*uL
	subsd	%xmm8, %xmm7
	divsd	%xmm3, %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm6, 128(%rsp)

	// F = FL + S*(US - UL)
	movl	$5, %ecx
	movq	%r15, %rax
	leaq	112(%rsp), %rsi       // FL (reuse)
	leaq	32(%rsp), %rdi        // UL
	leaq	96(%rsp), %rdx        // US
	movsd	%xmm1, %xmm0          // S
.Lmrst_loop:
	movsd	(%rsi), %xmm3        // FL[i]
	movsd	(%rdx), %xmm4        // US[i]
	movsd	(%rdi), %xmm5        // UL[i]
	subsd	%xmm5, %xmm4
	mulsd	%xmm0, %xmm4
	addsd	%xmm4, %xmm3
	movsd	%xmm3, (%rax)
	addq	$8, %rsi
	addq	$8, %rdi
	addq	$8, %rdx
	addq	$8, %rax
	decl	%ecx
	jnz	.Lmrst_loop
	jmp	.Lriemann_done

.Lqs_neg:
	// Check SR >= 0
	movsd	24(%rsp), %xmm0      // SR
	pxor	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jb	.Lboth_neg

	// qs < 0, SR >= 0: use right state
	movsd	24(%rsp), %xmm0      // SR
	movapd	%xmm0, %xmm1          // S = SR
	movapd	%xmm0, %xmm2
	subsd	8(%r13), %xmm2        // SR-uR = nR
	movapd	%xmm0, %xmm3
	movsd	-16(%rbp), %xmm4      // qs
	subsd	%xmm4, %xmm3          // SR-qs = dR

	movsd	72(%rsp), %xmm5
	mulsd	%xmm2, %xmm5
	divsd	%xmm3, %xmm5
	movsd	%xmm5, 96(%rsp)

	movsd	%xmm5, %xmm6
	mulsd	%xmm4, %xmm6
	movsd	%xmm6, 104(%rsp)

	movsd	88(%rsp), %xmm6
	mulsd	%xmm2, %xmm6
	divsd	%xmm3, %xmm6
	movsd	%xmm6, 112(%rsp)

	movsd	96(%rsp), %xmm6      // reuse from before, but this is UR[3]
	// need to reload UR[3]
	movsd	96(%rsp), %xmm6
	mulsd	%xmm2, %xmm6
	divsd	%xmm3, %xmm6
	movsd	%xmm6, 120(%rsp)

	movsd	104(%rsp), %xmm6
	mulsd	%xmm2, %xmm6
	divsd	%xmm3, %xmm6
	movsd	-24(%rbp), %xmm7
	mulsd	%xmm4, %xmm7
	movsd	16(%r13), %xmm8
	mulsd	8(%r13), %xmm8
	subsd	%xmm8, %xmm7
	divsd	%xmm3, %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm6, 128(%rsp)

	movl	$5, %ecx
	movq	%r15, %rax
	leaq	152(%rsp), %rsi       // FR
	leaq	72(%rsp), %rdi        // UR
	leaq	96(%rsp), %rdx        // US
	movsd	%xmm1, %xmm0          // S
.Lmrst_loop2:
	movsd	(%rsi), %xmm3
	movsd	(%rdx), %xmm4
	movsd	(%rdi), %xmm5
	subsd	%xmm5, %xmm4
	mulsd	%xmm0, %xmm4
	addsd	%xmm4, %xmm3
	movsd	%xmm3, (%rax)
	addq	$8, %rsi
	addq	$8, %rdi
	addq	$8, %rdx
	addq	$8, %rax
	decl	%ecx
	jnz	.Lmrst_loop2
	jmp	.Lriemann_done

.Lboth_neg:
	// F = FR
	movl	$5, %ecx
	movq	%r15, %rax
	leaq	152(%rsp), %rsi
.Lcopy_fr2:
	movsd	(%rsi), %xmm0
	movsd	%xmm0, (%rax)
	addq	$8, %rsi
	addq	$8, %rax
	decl	%ecx
	jnz	.Lcopy_fr2

.Lriemann_done:
	addq	$192, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.section .rodata
.Lone:		.double 1.0
.Lp5:		.double 0.5
.Lten:		.double 10.0
.Ltwo:		.double 2.0
.Lp85:		.double 0.85
.Lp75:		.double 0.75
.Lb1coef:	.double 1.0833333333333333
.Lq25:		.double 0.25
.Ltiny99:	.double 1e-99
.Ltiny36:	.double 1e-36
.Lp1:		.double 0.1
.Lp3:		.double 0.3
.Lp6:		.double 0.6
.Lthird:	.double 0.3333333333333333
.L5six:		.double 0.8333333333333334
.L11six:	.double 1.8333333333333333
.Lm1six:	.double -0.16666666666666666
.Lm7six:	.double -1.1666666666666667
.Labsmask:	.quad 0x7fffffffffffffff
