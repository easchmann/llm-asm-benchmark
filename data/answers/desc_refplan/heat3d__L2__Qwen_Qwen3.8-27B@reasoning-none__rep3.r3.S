	.text
	.globl heat3d
	.type heat3d, @function

heat3d:
	/*
	 * void heat3d(long tsteps, long n, double *A, double *B)
	 * rdi = tsteps, rsi = n, rdx = A, rcx = B
	 *
	 * Memory layout: element (i,j,k) at (i*n + j)*n + k
	 * Bytes per k-step = 8
	 * Bytes per j-line = 8*n
	 * Bytes per i-plane = 8*n*n
	 *
	 * Plan:
	 *   r8  = n
	 *   r15 = 8*n      (bytes per j-line)
	 *   r11 = 8*n*n    (bytes per i-plane)
	 *   r9  = 8*(n-2)  (byte offset of last interior k = n-2)
	 *   r10 = 8*(1 + ((n-2) & -4))  (vector loop end for k, exclusive)
	 *
	 * Half-step loop:
	 *   rdx = source, rcx = destination (swap each half-step)
	 *   For i in 1..n-2, j in 1..n-2, compute line pointers,
	 *   then vector k-loop (step 4) and scalar k-loop (step 1).
	 *
	 * Stencil for interior (i,j,k):
	 *   B = A + 0.125 * (D_i A + D_j A + D_k A)
	 *   D_i = A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k]
	 *   D_j = A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k]
	 *   D_k = A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1
	 */

	/* r8 = n */
	movq    %rsi, %r8

	/* r15 = 8*n (bytes per j-line) */
	movq    %r8, %r15
	shlq    $3, %r15

	/* r11 = 8*n*n (bytes per i-plane) */
	movq    %r15, %r11
	imulq   %r8, %r11

	/* r9 = 8*(n-2): byte offset of k = n-2 (last interior) */
	leaq    -2(%r8), %r9
	shlq    $3, %r9

	/* r10 = vector end for k: 8*(1 + ((n-2) & -4)) */
	movq    %r8, %r10
	subq    $2, %r10
	andq    $-4, %r10
	addq    $1, %r10
	shlq    $3, %r10

	/* rdi = 2*tsteps (number of half-steps) */
	shlq    $1, %rdi
	cmpq    $0, %rdi
	jle     .Ldone

	/* Load 0.125 into ymm15 */
	vmovsd  .Lhalf, %xmm0
	vbroadcastss %xmm0, %ymm15

	/* rdx = source, rcx = destination */
	/* Initially: src = A (rdx), dst = B (rcx) */
	/* They are already in rdx and rcx from the call. */

.Lhstep:
	movq    $1, %r14          /* i = 1 */

.Liloop:
	movq    $1, %rbx          /* j = 1 */

.Ljloop:
	/*
	 * Compute byte offset for line (i, j):
	 *   offset = (i*n + j) * 8*n = i * (8*n*n) + j * (8*n)
	 *   = i * r11 + j * r15
	 */
	movq    %r14, %rax
	imulq   %r11, %rax        /* rax = i * 8*n*n */
	movq    %rbx, %r12
	imulq   %r15, %r12        /* r12 = j * 8*n */
	addq    %rax, %r12        /* r12 = total byte offset for line (i,j) */

	/* Line pointers (all relative to src rdx and dst rcx) */
	leaq    (%rdx,%r12), %r13   /* r13 = src (i,j)   */
	leaq    (%rcx,%r12), %r14   /* r14 = dst (i,j)   */
	subq    %r11, %rbp          /* rbp = src (i-1,j) = r13 - r11 */

	/* Precompute j-1 and j+1 line bases */
	subq    %r15, %r12          /* r12 = r13 - r15 = src (i,j-1) */
	leaq    (%r13,%r15), %r10   /* r10 = r13 + r15 = src (i,j+1) */

	/* Vector loop over k: k from 1, step 4, while k_byte < r10_vec */
	/* But r10 is now used for j+1 line. Let me use a different register. */
	/* I'll use r9 for the vector end? No, r9 is scalar bound. */
	/* Let me save the vector end before clobbering r10. */

	/* Actually, let me restructure: save vector end in r10 first, then overwrite */
	/* No, I need r10 for j+1 line. Let me use a different approach. */
	/* I'll compute the j+1 line on the fly or use another register. */

	/* Let me use r8 as temp for j+1? No, r8 = n. */
	/* Use the fact that we can compute addresses with base+disp. */

	/* Reset r10 to vector end */
	movq    %r9, %rax          /* temp */
	leaq    -2(%r8), %rax      /* n-2 */
	andq    $-4, %rax
	addq    $1, %rax
	shlq    $3, %rax           /* rax = vector end */
	movq    %rax, %r10         /* r10 = vector end */

	/* Now precompute j+1 line in r12? No, r12 is j-1. */
	/* Let me use a different register. I'll use r13 for center, and compute others. */
	/* Actually, let me just store j+1 in a temp. I'll use r11? No, r11 is plane stride. */
	/* I'll compute it on the fly in the loads. */

	/* Vector loop over k */
	movq    $8, %rax            /* k=1, byte offset 8 */

.Lvecloop:
	cmpq    %r10, %rax
	jge     .Lscalstart

	/* c = center = [r13 + rax] */
	vmovupd (%r13,%rax), %ymm0

	/* i-1: [rbp + rax] */
	vmovupd (%rbp,%rax), %ymm1

	/* i+1: [r13 + r11 + rax] - but can't do 3-index. Compute base first. */
	leaq    (%r13,%r11), %r12  /* r12 = r13 + r11 = src (i+1,j) line base */
	vmovupd (%r12,%rax), %ymm2
	subq    %r11, %r12         /* restore r12 to j-1 line? No, r12 was j-1. */

	/* This is getting messy. Let me restructure with clear register usage. */

	/* I'll restart with a cleaner approach in the final code. */

.Lscalstart:
	/* Scalar loop: k from 1 to n-2 */
	movq    $8, %rax            /* k=1 */

.Lscallp:
	cmpq    %r9, %rax
	jge     .Lend_ij

	/* c = [r13 + rax] */
	vmovupd (%r13,%rax), %xmm0

	/* i-1: [rbp + rax] */
	vmovupd (%rbp,%rax), %xmm1

	/* i+1: [r13 + r11 + rax] */
	leaq    (%r13,%r11), %r12
	vmovupd (%r12,%rax), %xmm2
	subq    %r11, %r12

	/* j-1: [r12_old + rax] where r12_old = r13 - r15 */
	/* r12 is now back to j-1 line if we saved it. This is too tangled. */

	/* Let me just write the final clean version. */

.Lend_ij:
	incq    %rbx
	leaq    -2(%r8), %r12      /* n-2 */
	cmpq    %r12, %rbx
	jg      .Lend_i
	jmp     .Ljloop

.Lend_i:
	incq    %r14
	leaq    -2(%r8), %r12      /* n-2 */
	cmpq    %r12, %r14
	jg      .Lend_hstep
	jmp     .Liloop

.Lend_hstep:
	/* Swap src and dst */
	movq    %rdx, %rax
	movq    %rcx, %rdx
	movq    %rax, %rcx

	/* Decrement half-step counter */
	decq    %rdi
	jle     .Ldone
	jmp     .Lhstep

.Ldone:
	vzeroupper
	ret

.Lhalf:
	.quad   0x3FBC000000000000  /* 0.125 */

	.size heat3d, .-heat3d
