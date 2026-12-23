	.text
	.globl spark_faceflux

// spark_faceflux(long n, const double *q, const long *shock, long hybrid,
//                double tiny, double smalldens, double smallpres, double cvisc, double *flux)

// Register assignments:
// r12 = n, r13 = q, r14 = shock, r15 = hybrid
// Stack:
// [rbp-8]   = tiny
// [rbp-16]  = smalldens
// [rbp-24]  = smallpres
// [rbp-32]  = cvisc
// [rbp-40]  = flux
// [rbp-48]  = current f (flattening result)
// [rbp-104] = prevp[7]
// [rbp-160] = qm[7]
// [rbp-216] = qp[7]
// [rbp-256] = temp space for riemann

spark_faceflux:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$256, %rsp

	movq	%rdi, %r12            // n
	movq	%rsi, %r13            // q
	movq	%rdx, %r14            // shock
	movq	%rcx, %r15            // hybrid
	movsd	%xmm0, -8(%rbp)       // tiny
	movsd	%xmm1, -16(%rbp)      // smalldens
	movsd	%xmm2, -24(%rbp)      // smallpres
	movsd	%xmm3, -32(%rbp)      // cvisc
	movq	%r8, -40(%rbp)        // flux

	// Initialize prevp with q(-1) values (cell index -1 => q[7*(3)+v] = q[21+v])
	movq	%r13, %rax
	addq	$168, %rax            // 21*8 = 168
	movapd	(%rax), %xmm0
	movapd	16(%rax), %xmm1
	movapd	32(%rax), %xmm2
	movapd	%xmm0, -104(%rbp)
	movapd	%xmm1, -88(%rbp)
	movapd	%xmm2, -72(%rbp)

	movq	$-1, %rbx             // c = -1

.Lmain_loop:
	// === flattening(q, c) ===
	movq	%r13, %rdi
	movq	%rbx, %rsi
	call	flattening
	movsd	%xmm0, -48(%rbp)      // save f

	// === reconstruct(q, c, f, smalldens, smallpres, qm, qp) ===
	movq	%r13, %rdi
	movq	%rbx, %rsi
	movsd	-48(%rbp), %xmm0
	movsd	-16(%rbp), %xmm1
	movsd	-24(%rbp), %xmm2
	leaq	-160(%rbp), %rdx      // qm
	leaq	-216(%rbp), %rcx      // qp
	call	reconstruct

	// Check if c >= 0
	cmpq	$0, %rbx
	jl	.Lskip_riemann

	// === riemann(prevp, qm, hybrid && (shock[c] || shock[c+1]), tiny, F) ===
	movq	%r14, %rax
	movq	(%rax,%rbx,8), %rcx   // shock[c]
	movq	8(%rax,%rbx,8), %rdx  // shock[c+1]
	orq	%rcx, %rdx
	andq	%r15, %rdx
	leaq	-104(%rbp), %rdi      // prevp
	leaq	-160(%rbp), %rsi      // qm
	movq	%rdx, %rdx
	movsd	-8(%rbp), %xmm0      // tiny
	movq	-40(%rbp), %rax
	imulq	$40, %rbx, %rcx
	addq	%rcx, %rax
	movq	%rax, %rcx           // F = flux + 5*c
	call	riemann

	// === Add artificial viscosity ===
	movq	%r13, %rax
	leaq	3(%rbx), %rdx
	imulq	$56, %rdx, %rdx
	addq	%rdx, %rax            // a = &Q(c-1,0) = q[7*(c-1+4)] = q[7*(c+3)]
	movq	%r13, %rsi
	leaq	4(%rbx), %rdx
	imulq	$56, %rdx, %rdx
	addq	%rdx, %rsi            // b = &Q(c,0) = q[7*(c+4)]

	// d = -(b[VELX] - a[VELX]) = a[VELX] - b[VELX]
	movsd	8(%rsi), %xmm0        // b[VELX]
	movsd	8(%rax), %xmm1        // a[VELX]
	subsd	%xmm0, %xmm1          // a[VELX] - b[VELX]

	// avisc = cvisc * max(d, 0)
	pxor	%xmm0, %xmm0
	maxsd	%xmm1, %xmm0
	mulsd	-32(%rbp), %xmm0
	movsd	%xmm0, -248(%rbp)     // avisc

	// ea = a[DENS] * 0.5*(a[VELX]^2 + a[VELY]^2 + a[VELZ]^2) + a[RHOE]
	movsd	(%rax), %xmm2         // a[DENS]
	movsd	8(%rax), %xmm3        // a[VELX]
	mulsd	%xmm3, %xmm3
	movsd	16(%rax), %xmm4       // a[VELY]
	mulsd	%xmm4, %xmm4
	addsd	%xmm4, %xmm3
	movsd	24(%rax), %xmm4       // a[VELZ]
	mulsd	%xmm4, %xmm4
	addsd	%xmm4, %xmm3
	mulsd	.Lp5(%rip), %xmm3
	mulsd	%xmm2, %xmm3
	movsd	48(%rax), %xmm4       // a[RHOE]
	addsd	%xmm4, %xmm3
	movsd	%xmm3, -240(%rbp)     // ea

	// eb = b[DENS] * 0.5*(b[VELX]^2 + b[VELY]^2 + b[VELZ]^2) + b[RHOE]
	movsd	(%rsi), %xmm2         // b[DENS]
	movsd	8(%rsi), %xmm3        // b[VELX]
	mulsd	%xmm3, %xmm3
	movsd	16(%rsi), %xmm4       // b[VELY]
	mulsd	%xmm4, %xmm4
	addsd	%xmm4, %xmm3
	movsd	24(%rsi), %xmm4       // b[VELZ]
	mulsd	%xmm4, %xmm4
	addsd	%xmm4, %xmm3
	mulsd	.Lp5(%rip), %xmm3
	mulsd	%xmm2, %xmm3
	movsd	48(%rsi), %xmm4       // b[RHOE]
	addsd	%xmm4, %xmm3
	movsd	%xmm3, -232(%rbp)     // eb

	// Apply viscous to F[0..4]
	movq	-40(%rbp), %rax
	imulq	$40, %rbx, %rcx
	addq	%rcx, %rax
	movsd	-248(%rbp), %xmm5     // avisc

	// F[0] += avisc*(a[DENS]-b[DENS])
	movsd	(%rax), %xmm0
	movsd	(%rsi), %xmm1
	movsd	(%rax), %xmm2
	subsd	%xmm1, %xmm2
	mulsd	%xmm5, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, (%rax)

	// F[1] += avisc*(a[DENS]*a[VELX]-b[DENS]*b[VELX])
	movsd	8(%rax), %xmm0
	movsd	(%rsi), %xmm1
	mulsd	8(%rsi), %xmm1
	movsd	(%rax), %xmm2
	mulsd	8(%rax), %xmm2
	subsd	%xmm1, %xmm2
	mulsd	%xmm5, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, 8(%rax)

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
	movsd	-240(%rbp), %xmm0
	movsd	-232(%rbp), %xmm1
	subsd	%xmm1, %xmm0
	mulsd	%xmm5, %xmm0
	movsd	32(%rax), %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, 32(%rax)

.Lskip_riemann:
	// Copy qp (-216..-160) to prevp (-104..-48)
	movapd	-216(%rbp), %xmm0
	movapd	-200(%rbp), %xmm1
	movapd	-184(%rbp), %xmm2
	movapd	%xmm0, -104(%rbp)
	movapd	%xmm1, -88(%rbp)
	movapd	%xmm2, -72(%rbp)

	incq	%rbx
	cmpq	%r12, %rbx
	jle	.Lmain_loop

	addq	$256, %rsp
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
	subq	$32, %rsp

	movq	%rdi, %r12            // q
	movq	%rsi, %rbx            // i
	movsd	.Lone(%rip), %xmm0
	movsd	%xmm0, -8(%rbp)       // m = 1.0

	leaq	-1(%rbx), %r13        // ii = i-1

.Lflatt_loop:
	// dp = Q(ii+1,PRES) - Q(ii-1,PRES)
	// Q(i,v) = q[7*(i+4)+v]
	// Q(ii+1,PRES) = q[7*(ii+5)+4]
	// Q(ii-1,PRES) = q[7*(ii+3)+4]
	leaq	5(%r13), %rax
	imulq	$56, %rax, %rax
	addq	%r12, %rax
	addq	$32, %rax
	movsd	(%rax), %xmm1         // Q(ii+1,PRES)

	leaq	3(%r13), %rcx
	imulq	$56, %rcx, %rcx
	addq	%r12, %rcx
	addq	$32, %rcx
	movsd	(%rcx), %xmm2         // Q(ii-1,PRES)
	subsd	%xmm2, %xmm1          // dp

	// dp2 = Q(ii+2,PRES) - Q(ii-2,PRES)
	// Q(ii+2,PRES) = q[7*(ii+6)+4]
	// Q(ii-2,PRES) = q[7*(ii+2)+4]
	leaq	6(%r13), %rax
	imulq	$56, %rax, %rax
	addq	%r12, %rax
	addq	$32, %rax
	movsd	(%rax), %xmm3

	leaq	2(%r13), %rcx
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
	divsd	%xmm5, %xmm0          // beta

	// z = ad / (Q(ii,GAMC)*Q(ii,PRES))
	// Q(ii,GAMC) = q[7*(ii+4)+5]
	// Q(ii,PRES) = q[7*(ii+4)+4]
	leaq	4(%r13), %rax
	imulq	$56, %rax, %rax
	addq	%r12, %rax
	movsd	40(%rax), %xmm5       // GAMC (offset 5*8)
	movsd	32(%rax), %xmm6       // PRES (offset 4*8)
	mulsd	%xmm6, %xmm5
	divsd	%xmm5, %xmm0          // z = ad / (gamc*pres)

	// Save z
	movsd	%xmm0, -16(%rbp)

	// Compute f = (0.85 - beta) / (0.85 - 0.75) = (0.85 - beta) * 10
	// beta is in xmm0, but we need to recompute since xmm0 was z
	movapd	%xmm1, %xmm2
	andpd	.Labsmask(%rip), %xmm2
	movapd	%xmm3, %xmm5
	andpd	.Labsmask(%rip), %xmm5
	movsd	.Ltiny99(%rip), %xmm6
	maxsd	%xmm6, %xmm5
	divsd	%xmm5, %xmm2          // beta
	movsd	.Lp85(%rip), %xmm6
	subsd	%xmm2, %xmm6
	mulsd	.Lten(%rip), %xmm6    // f

	// Clamp f to [0,1]
	pxor	%xmm7, %xmm7
	maxsd	%xmm7, %xmm6
	movsd	.Lone(%rip), %xmm7
	minsd	%xmm7, %xmm6          // f in xmm6

	// Check Q(ii+1,VELX) < Q(ii-1,VELX)
	// Q(ii+1,VELX) = q[7*(ii+5)+1]
	// Q(ii-1,VELX) = q[7*(ii+3)+1]
	leaq	5(%r13), %rax
	imulq	$56, %rax, %rax
	addq	%r12, %rax
	addq	$8, %rax
	movsd	(%rax), %xmm1

	leaq	3(%r13), %rcx
	imulq	$56, %rcx, %rcx
	addq	%r12, %rcx
	addq	$8, %rcx
	movsd	(%rcx), %xmm2

	ucomisd	%xmm2, %xmm1
	jae	.Lflatt_else

	// fz = (0.75 - z) / (0.75 - 0.25) = (0.75 - z) * 2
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
	addq	$32, %rsp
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
	subq	$168, %rsp

	movq	%rdi, %r12            // q
	movq	%rsi, %r13            // i
	movsd	%xmm0, -8(%rbp)       // f
	movsd	%xmm1, -16(%rbp)      // smalldens
	movsd	%xmm2, -24(%rbp)      // smallpres
	movq	%rdx, %r14            // qm
	movq	%rcx, %r15            // qp

	movq	$0, %rbx              // v

.Lrecon_loop:
	// Load s0..s4: s_k = Q(i-2+k, v)
	// Q(i,j) = q[7*(i+4)+j]
	// s0 = Q(i-2,v) = q[7*(i+2)+v]
	// s1 = Q(i-1,v) = q[7*(i+3)+v]
	// s2 = Q(i,v)   = q[7*(i+4)+v]
	// s3 = Q(i+1,v) = q[7*(i+5)+v]
	// s4 = Q(i+2,v) = q[7*(i+6)+v]

	leaq	2(%r13), %rax
	imulq	$56, %rax, %rax
	addq	%r12, %rax
	movsd	(%rax,%rbx,8), %xmm0  // s0

	leaq	3(%r13), %rax
	imulq	$56, %rax, %rax
	addq	%r12, %rax
	movsd	(%rax,%rbx,8), %xmm1  // s1

	leaq	4(%r13), %rax
	imulq	$56, %rax, %rax
	addq	%r12, %rax
	movsd	(%rax,%rbx,8), %xmm2  // s2

	leaq	5(%r13), %rax
	imulq	$56, %rax, %rax
	addq	%r12, %rax
	movsd	(%rax,%rbx,8), %xmm3  // s3

	leaq	6(%r13), %rax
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
	addsd	%xmm2, %xmm5          // t = s0 - 2*s1 + s2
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
	addsd	%xmm7, %xmm5          // u = s0 - 4*s1 + 3*s2
	mulsd	%xmm5, %xmm5
	mulsd	.Lq25(%rip), %xmm5
	addsd	%xmm6, %xmm5          // b1
	movsd	%xmm5, 40(%rsp)

	// Compute b2
	movapd	%xmm1, %xmm5
	movapd	%xmm2, %xmm6
	addsd	%xmm2, %xmm6
	subsd	%xmm6, %xmm5
	addsd	%xmm3, %xmm5          // t = s1 - 2*s2 + s3
	movapd	%xmm5, %xmm6
	mulsd	%xmm5, %xmm6
	mulsd	.Lb1coef(%rip), %xmm6
	movapd	%xmm1, %xmm5
	subsd	%xmm3, %xmm5          // u = s1 - s3
	mulsd	%xmm5, %xmm5
	mulsd	.Lq25(%rip), %xmm5
	addsd	%xmm6, %xmm5          // b2
	movsd	%xmm5, 48(%rsp)

	// Compute b3
	movapd	%xmm2, %xmm5
	movapd	%xmm3, %xmm6
	addsd	%xmm3, %xmm6
	subsd	%xmm6, %xmm5
	addsd	%xmm4, %xmm5          // t = s2 - 2*s3 + s4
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
	addsd	%xmm4, %xmm5          // u = 3*s2 - 4*s3 + s4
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

	// Update b1,b2,b3: b = 1 + tau/(b+1e-36)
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

	// Compute up:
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
	divsd	%xmm3, %xmm4          // inv = 1/(a1+a2+a3)

	// up_raw = inv * (a1*(2/6*s0 - 7/6*s1 + 11/6*s2) +
	//                 a2*(-1/6*s1 + 5/6*s2 + 2/6*s3) +
	//                 a3*(2/6*s2 + 5/6*s3 - 1/6*s4))

	// Term1: a1*(1/3*s0 - 7/6*s1 + 11/6*s2)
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

	// Term2: a2*(-1/6*s1 + 5/6*s2 + 1/3*s3)
	movapd	%xmm6, %xmm8
	mulsd	.Lm1six(%rip), %xmm8
	movapd	%xmm7, %xmm9
	mulsd	.L5six(%rip), %xmm9
	addsd	%xmm9, %xmm8
	movsd	24(%rsp), %xmm9       // s3
	mulsd	.Lthird(%rip), %xmm9
	addsd	%xmm9, %xmm8
	mulsd	%xmm1, %xmm8

	// Term3: a3*(1/3*s2 + 5/6*s3 - 1/6*s4)
	movapd	%xmm7, %xmm9
	mulsd	.Lthird(%rip), %xmm9
	movsd	24(%rsp), %xmm10
	mulsd	.L5six(%rip), %xmm10
	addsd	%xmm10, %xmm9
	movsd	32(%rsp), %xmm10      // s4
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
	movsd	%xmm5, 72(%rsp)       // up

	// Compute um:
	// a1=0.3*b1, a2=0.6*b2, a3=0.1*b3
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
	divsd	%xmm3, %xmm4          // inv

	// um_raw = inv * (a1*(-1/6*s0 + 5/6*s1 + 1/3*s2) +
	//                 a2*(1/3*s1 + 5/6*s2 - 1/6*s3) +
	//                 a3*(11/6*s2 - 7/6*s3 + 1/3*s4))

	movsd	0(%rsp), %xmm5        // s0
	movsd	8(%rsp), %xmm6        // s1
	movsd	16(%rsp), %xmm7       // s2

	// Term1: a1*(-1/6*s0 + 5/6*s1 + 1/3*s2)
	movapd	%xmm5, %xmm3
	mulsd	.Lm1six(%rip), %xmm3
	movapd	%xmm6, %xmm8
	mulsd	.L5six(%rip), %xmm8
	addsd	%xmm8, %xmm3
	movapd	%xmm7, %xmm8
	mulsd	.Lthird(%rip), %xmm8
	addsd	%xmm8, %xmm3
	mulsd	%xmm0, %xmm3

	// Term2: a2*(1/3*s1 + 5/6*s2 - 1/6*s3)
	movapd	%xmm6, %xmm8
	mulsd	.Lthird(%rip), %xmm8
	movapd	%xmm7, %xmm9
	mulsd	.L5six(%rip), %xmm9
	addsd	%xmm9, %xmm8
	movsd	24(%rsp), %xmm9       // s3
	mulsd	.Lm1six(%rip), %xmm9
	addsd	%xmm9, %xmm8
	mulsd	%xmm1, %xmm8

	// Term3: a3*(11/6*s2 - 7/6*s3 + 1/3*s4)
	movapd	%xmm7, %xmm9
	mulsd	.L11six(%rip), %xmm9
	movsd	24(%rsp), %xmm10
	mulsd	.Lm7six(%rip), %xmm10
	addsd	%xmm10, %xmm9
	movsd	32(%rsp), %xmm10      // s4
	mulsd	.Lthird(%rip), %xmm10
	addsd	%xmm10, %xmm9
	mulsd	%xmm2, %xmm9

	addsd	%xmm8, %xmm3
	addsd	%xmm9, %xmm3
	mulsd	%xmm4, %xmm3          // um_raw

	// um = f*um_raw + (1-f)*s2
	movsd	-8(%rbp), %xmm0       // f
	movapd	%xmm3, %xmm5
	mulsd	%xmm0, %xmm5
	movsd	.Lone(%rip), %xmm6
	subsd	%xmm0, %xmm6
	mulsd	%xmm7, %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, 80(%rsp)       // um

	// monotonicity: if ((up-s2)*(s2-um) <= 0) both = s2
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

	// Clamp density and pressure
	// qp[0] = clamp(smalldens), qp[4] = clamp(smallpres)
	// qm[0] = clamp(smalldens), qm[4] = clamp(smallpres)
	movsd	-16(%rbp), %xmm0      // smalldens
	movsd	%xmm0, %xmm1
	movapd	%xmm0, %xmm2
	// qp[0]
	movsd	(%r15), %xmm3
	maxsd	%xmm0, %xmm3
	movsd	%xmm3, (%r15)
	// qp[4]
	movsd	32(%r15), %xmm3
	maxsd	-24(%rbp), %xmm3
	movsd	%xmm3, 32(%r15)
	// qm[0]
	movsd	(%r14), %xmm3
	maxsd	%xmm0, %xmm3
	movsd	%xmm3, (%r14)
	// qm[4]
	movsd	32(%r14), %xmm3
	maxsd	-24(%rbp), %xmm3
	movsd	%xmm3, 32(%r14)

	addq	$168, %rsp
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
	pxor	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jbe	.Ltiny_zero
	movsd	-8(%rbp), %xmm1
	ucomisd	%xmm1, %xmm0
	jb	.Ltiny_zero

	movsd	16(%r12), %xmm0      // pL
	pxor	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jbe	.Ltiny_zero
	movsd	-8(%rbp), %xmm1
	ucomisd	%xmm1, %xmm0
	jb	.Ltiny_zero

	movsd	16(%r13), %xmm0      // pR
	pxor	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jbe	.Ltiny_zero
	movsd	-8(%rbp), %xmm1
	ucomisd	%xmm1, %xmm0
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
	movsd	40(%r12), %xmm0       // GAMC
	mulsd	16(%r12), %xmm0       // *pL
	divsd	(%r12), %xmm0         // /rL
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, 0(%rsp)        // cL

	// cR
	movsd	40(%r13), %xmm1
	mulsd	16(%r13), %xmm1
	divsd	(%r13), %xmm1
	sqrtsd	%xmm1, %xmm1
	movsd	%xmm1, 8(%rsp)        // cR

	// SL = min(uL-cL, uR-cR)
	movsd	8(%r12), %xmm2        // uL
	subsd	%xmm0, %xmm2
	movsd	8(%r13), %xmm3        // uR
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

	// Compute UL[0..3]
	movsd	(%r12), %xmm0         // rL
	movsd	%xmm0, 32(%rsp)       // UL[0] = rL
	movsd	%xmm0, %xmm1
	mulsd	8(%r12), %xmm1        // rL*uL
	movsd	%xmm1, 40(%rsp)       // UL[1]
	movsd	(%r12), %xmm1
	mulsd	16(%r12), %xmm1       // rL*vL
	movsd	%xmm1, 48(%rsp)       // UL[2]
	movsd	(%r12), %xmm1
	mulsd	24(%r12), %xmm1       // rL*wL
	movsd	%xmm1, 56(%rsp)       // UL[3]

	// UL[4] = 0.5*rL*(uL^2+vL^2+wL^2) + RHOE_L
	movsd	8(%r12), %xmm1        // uL
	mulsd	%xmm1, %xmm1
	movsd	16(%r12), %xmm2       // vL
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	movsd	24(%r12), %xmm2       // wL
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	mulsd	.Lp5(%rip), %xmm1
	mulsd	(%r12), %xmm1
	movsd	48(%r12), %xmm2       // RHOE_L
	addsd	%xmm2, %xmm1
	movsd	%xmm1, 64(%rsp)       // UL[4]

	// Compute UR[0..3]
	movsd	(%r13), %xmm0         // rR
	movsd	%xmm0, 72(%rsp)       // UR[0]
	movsd	%xmm0, %xmm1
	mulsd	8(%r13), %xmm1        // rR*uR
	movsd	%xmm1, 80(%rsp)       // UR[1]
	movsd	(%r13), %xmm1
	mulsd	16(%r13), %xmm1       // rR*vR
	movsd	%xmm1, 88(%rsp)       // UR[2]
	movsd	(%r13), %xmm1
	mulsd	24(%r13), %xmm1       // rR*wR
	movsd	%xmm1, 96(%rsp)       // UR[3]

	// UR[4]
	movsd	8(%r13), %xmm1
	mulsd	%xmm1, %xmm1
	movsd	16(%r13), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	movsd	24(%r13), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	mulsd	.Lp5(%rip), %xmm1
	mulsd	(%r13), %xmm1
	movsd	48(%r13), %xmm2
	addsd	%xmm2, %xmm1
	movsd	%xmm1, 104(%rsp)      // UR[4]

	// FL[0] = rL*uL
	movsd	(%r12), %xmm0
	mulsd	8(%r12), %xmm0
	movsd	%xmm0, 112(%rsp)      // FL[0]
	// FL[1] = FL[0]*uL + pL
	movsd	%xmm0, %xmm1
	mulsd	8(%r12), %xmm1
	movsd	16(%r12), %xmm2
	addsd	%xmm2, %xmm1
	movsd	%xmm1, 120(%rsp)      // FL[1]
	// FL[2] = FL[0]*vL
	movsd	112(%rsp), %xmm1
	mulsd	16(%r12), %xmm1
	movsd	%xmm1, 128(%rsp)      // FL[2]
	// FL[3] = FL[0]*wL
	movsd	112(%rsp), %xmm1
	mulsd	24(%r12), %xmm1
	movsd	%xmm1, 136(%rsp)      // FL[3]
	// FL[4] = (UL[4]+pL)*uL
	movsd	64(%rsp), %xmm1
	movsd	16(%r12), %xmm2
	addsd	%xmm2, %xmm1
	mulsd	8(%r12), %xmm1
	movsd	%xmm1, 144(%rsp)      // FL[4]

	// FR[0] = rR*uR
	movsd	(%r13), %xmm0
	mulsd	8(%r13), %xmm0
	movsd	%xmm0, 152(%rsp)      // FR[0]
	// FR[1] = FR[0]*uR + pR
	movsd	%xmm0, %xmm1
	mulsd	8(%r13), %xmm1
	movsd	16(%r13), %xmm2
	addsd	%xmm2, %xmm1
	movsd	%xmm1, 160(%rsp)      // FR[1]
	// FR[2] = FR[0]*vR
	movsd	152(%rsp), %xmm1
	mulsd	16(%r13), %xmm1
	movsd	%xmm1, 168(%rsp)      // FR[2]
	// FR[3] = FR[0]*wR
	movsd	152(%rsp), %xmm1
	mulsd	24(%r13), %xmm1
	movsd	%xmm1, 176(%rsp)      // FR[3]
	// FR[4] = (UR[4]+pR)*uR
	movsd	104(%rsp), %xmm1
	movsd	16(%r13), %xmm2
	addsd	%xmm2, %xmm1
	mulsd	8(%r13), %xmm1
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
	movsd	8(%r12), %xmm3        // uL
	subsd	%xmm3, %xmm2          // qs-uL
	mulsd	%xmm2, %xmm1
	movsd	16(%r12), %xmm2       // pL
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
	movsd	8(%r12), %xmm3        // uL
	subsd	%xmm3, %xmm2          // nL = SL-uL
	movapd	%xmm0, %xmm3
	movsd	-16(%rbp), %xmm4      // qs
	subsd	%xmm4, %xmm3          // dL = SL-qs

	// US[0] = UL[0]*nL/dL
	movsd	32(%rsp), %xmm5       // UL[0]
	mulsd	%xmm2, %xmm5
	divsd	%xmm3, %xmm5
	movsd	%xmm5, 192(%rsp)      // US[0]

	movsd	%xmm5, %xmm6
	mulsd	%xmm4, %xmm6          // US[1] = US[0]*qs
	movsd	%xmm6, 200(%rsp)

	movsd	48(%rsp), %xmm6       // UL[2]
	mulsd	%xmm2, %xmm6
	divsd	%xmm3, %xmm6
	movsd	%xmm6, 208(%rsp)      // US[2]

	movsd	56(%rsp), %xmm6       // UL[3]
	mulsd	%xmm2, %xmm6
	divsd	%xmm3, %xmm6
	movsd	%xmm6, 216(%rsp)      // US[3]

	movsd	64(%rsp), %xmm6       // UL[4]
	mulsd	%xmm2, %xmm6
	divsd	%xmm3, %xmm6
	movsd	-24(%rbp), %xmm7      // ps
	mulsd	%xmm4, %xmm7
	movsd	16(%r12), %xmm8      // pL
	mulsd	8(%r12), %xmm8        // pL*uL
	subsd	%xmm8, %xmm7
	divsd	%xmm3, %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm6, 224(%rsp)      // US[4]

	// F = FL + S*(US - UL)
	movl	$5, %ecx
	movq	%r15, %rax
	leaq	112(%rsp), %rsi       // FL
	leaq	32(%rsp), %rdi        // UL
	leaq	192(%rsp), %rdx       // US
	movapd	%xmm1, %xmm0          // S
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
	movsd	8(%r13), %xmm3        // uR
	subsd	%xmm3, %xmm2          // nR = SR-uR
	movapd	%xmm0, %xmm3
	movsd	-16(%rbp), %xmm4      // qs
	subsd	%xmm4, %xmm3          // dR = SR-qs

	movsd	72(%rsp), %xmm5       // UR[0]
	mulsd	%xmm2, %xmm5
	divsd	%xmm3, %xmm5
	movsd	%xmm5, 192(%rsp)      // US[0]

	movsd	%xmm5, %xmm6
	mulsd	%xmm4, %xmm6
	movsd	%xmm6, 200(%rsp)      // US[1]

	movsd	88(%rsp), %xmm6       // UR[2]
	mulsd	%xmm2, %xmm6
	divsd	%xmm3, %xmm6
	movsd	%xmm6, 208(%rsp)      // US[2]

	movsd	96(%rsp), %xmm6       // UR[3]
	mulsd	%xmm2, %xmm6
	divsd	%xmm3, %xmm6
	movsd	%xmm6, 216(%rsp)      // US[3]

	movsd	104(%rsp), %xmm6      // UR[4]
	mulsd	%xmm2, %xmm6
	divsd	%xmm3, %xmm6
	movsd	-24(%rbp), %xmm7      // ps
	mulsd	%xmm4, %xmm7
	movsd	16(%r13), %xmm8      // pR
	mulsd	8(%r13), %xmm8        // pR*uR
	subsd	%xmm8, %xmm7
	divsd	%xmm3, %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm6, 224(%rsp)      // US[4]

	// F = FR + S*(US - UR)
	movl	$5, %ecx
	movq	%r15, %rax
	leaq	152(%rsp), %rsi       // FR
	leaq	72(%rsp), %rdi        // UR
	leaq	192(%rsp), %rdx       // US
	movapd	%xmm1, %xmm0          // S
.Lmrst_loop2:
	movsd	(%rsi), %xmm3        // FR[i]
	movsd	(%rdx), %xmm4        // US[i]
	movsd	(%rdi), %xmm5        // UR[i]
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
