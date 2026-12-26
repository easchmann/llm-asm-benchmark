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
	 */

	/* Save callee-saved registers */
	pushq   %rbx
	pushq   %rbp
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	/* Setup constants */
	/* r15 = 8*n (bytes per j-line) */
	movq    %rsi, %r15
	shlq    $3, %r15

	/* r11 = 8*n*n (bytes per i-plane) */
	movq    %r15, %r11
	imulq   %rsi, %r11

	/* Vector loop end for k: we need k+3 <= n-2, so k <= n-5 */
	/* Loop condition: k < n-4 (since k is integer, k <= n-5 means k < n-4) */
	/* In bytes: k_byte < 8*(n-4) */
	/* But we also need at least 4 elements, so n-4 > 1 => n > 5 */
	/* Let's compute: if n <= 5, skip vector part */
	/* r10 = 8*(n-4) if n >= 6, else 0 (to skip) */
	movq    %rsi, %r10
	subq    $4, %r10
	jl      .Lno_vec
	shlq    $3, %r10
	jmp     .Lvec_end_calc
.Lno_vec:
	movq    $0, %r10
.Lvec_end_calc:

	/* Scalar loop end: k < n-1, i.e., k <= n-2 */
	/* In bytes: k_byte < 8*(n-1) */
	movq    %rsi, %r9
	subq    $1, %r9
	shlq    $3, %r9

	/* rdi = 2*tsteps (number of half-steps) */
	shlq    $1, %rdi
	cmpq    $0, %rdi
	jle     .Ldone

	/* Load 0.125 into ymm15 */
	vmovsd  0x3FBC000000000000(%rip), %xmm0
	vbroadcastss %xmm0, %ymm15

	/* rdx = source, rcx = destination */
	/* Initially: src = A (rdx), dst = B (rcx) */

.Lhstep:
	movq    $1, %r14          /* i = 1 */

.Liloop:
	/* Check i <= n-2 */
	decq    %rsi
	cmpq    $0, %rsi
	jle     .Lend_i
	incq    %rsi

	movq    $1, %rbx          /* j = 1 */

.Ljloop:
	/* Check j <= n-2 */
	decq    %rsi
	cmpq    $0, %rsi
	jle     .Lend_j
	incq    %rsi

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

	/* Line pointers */
	leaq    (%rdx,%r12), %r13   /* r13 = src (i,j)   center line */
	leaq    (%rcx,%r12), %r14   /* r14 = dst (i,j)   center line */
	
	/* r12 = src (i-1,j) = r13 - r11 */
	leaq    -8(%r13), %rax
	subq    %r11, %rax
	addq    $8, %rax
	/* Actually, just do: */
	movq    %r13, %r12
	subq    %r11, %r12          /* r12 = src (i-1,j) */

	/* rbp = src (i+1,j) = r13 + r11 */
	leaq    (%r13,%r11), %rbp   /* rbp = src (i+1,j) */

	/* r10 was vector end, but we need j-1 line */
	/* Save vector end elsewhere? No, r10 is fixed. */
	/* Use r12 for j-1? No, r12 is i-1. */
	/* Let's use: */
	/* r12 = src (i-1,j) */
	/* rbp = src (i+1,j) */
	/* r10 is vector end, can't use. */
	/* Use r13 for center, r14 for dst. */
	/* For j-1: r13 - r15 */
	/* For j+1: r13 + r15 */
	/* We'll compute these on the fly or use temp regs. */
	/* Let's use: */
	/* r12 = src (i-1,j) */
	/* rbp = src (i+1,j) */
	/* j-1 base: r13 - r15 */
	/* j+1 base: r13 + r15 */
	/* We'll compute in loop or pre-compute. */
	/* Pre-compute j-1 and j+1 bases in registers? */
	/* We have r13 (center), r12 (i-1), rbp (i+1). */
	/* Let's use: */
	/* r12 = src (i-1,j) */
	/* rbp = src (i+1,j) */
	/* r10 = vector end (fixed) */
	/* r9 = scalar end (fixed) */
	/* r15 = jline stride */
	/* r11 = plane stride */
	/* r8 = n */
	/* r14 = dst center */
	/* r13 = src center */
	/* rbx = j */
	/* rdi = half-step count */
	/* rdx = src base */
	/* rcx = dst base */
	/* rax, r12, rbp are temps */
	/* Let's use: */
	/* r12 = src (i-1,j) */
	/* rbp = src (i+1,j) */
	/* For j-1: compute as r13 - r15 in address */
	/* For j+1: compute as r13 + r15 in address */
	/* But in vector loop, we need to load from these. */
	/* We can do: vmovupd (%r13,%rax,%r15,1) - no, that's not right. */
	/* Actually, we can't add two registers in address unless one is scaled. */
	/* So we need to pre-compute j-1 and j+1 bases. */
	/* Let's use: */
	/* r12 = src (i-1,j) */
	/* rbp = src (i+1,j) */
	/* r10 is vector end, can't use. */
	/* Let's use r12 for i-1, rbp for i+1. */
	/* For j-1 and j+1, we'll compute addresses on the fly using lea or add. */
	/* But in vector loop, we have many loads. */
	/* Alternative: use r12 for j-1, and compute i-1 on the fly? No. */
	/* Let's save i-1 and i+1 in r12 and rbp. */
	/* For j-1 and j+1, we'll use: */
	/* r13 - r15 for j-1 */
	/* r13 + r15 for j+1 */
	/* We can do: leaq (%r13,%r15), %rax for j+1, then vmovupd (%rax,%k). */
	/* That works. */

	/* Vector loop */
	cmpq    $0, %r10
	jle     .Lscalstart

	movq    $8, %rax            /* k_byte = 8 (k=1) */

.Lvecloop:
	cmpq    %r10, %rax
	jge     .Lscalstart

	/* Load center */
	vmovupd (%r13,%rax), %ymm0   /* center */
	vmovupd (%r13,%rax), %ymm7   /* center copy */

	/* D_i = (i+1) + (i-1) - 2*center */
	vmovupd (%rbp,%rax), %ymm1   /* i+1 */
	vmovupd (%r12,%rax), %ymm2   /* i-1 */
	vaddpd  %ymm1, %ymm2         /* ymm2 = (i+1)+(i-1) */
	vaddpd  %ymm0, %ymm0         /* ymm0 = 2*center */
	vsubpd  %ymm0, %ymm2         /* ymm2 = D_i */

	/* D_j = (j+1) + (j-1) - 2*center */
	leaq    (%r13,%r15), %r11    /* j+1 base */
	vmovupd (%r11,%rax), %ymm3   /* j+1 */
	leaq    -(%r15,%r13), %r11   /* j-1 base */
	vmovupd (%r11,%rax), %ymm4   /* j-1 */
	vaddpd  %ymm3, %ymm4         /* ymm4 = (j+1)+(j-1) */
	vsubpd  %ymm0, %ymm4         /* ymm4 = D_j */

	/* D_k = (k+1) + (k-1) - 2*center */
	vmovupd 8(%r13,%rax), %ymm5  /* k+1 */
	leaq    -8(%r13,%rax), %r11
	vmovupd (%r11), %ymm6        /* k-1 */
	vaddpd  %ymm5, %ymm6         /* ymm6 = (k+1)+(k-1) */
	vsubpd  %ymm0, %ymm6         /* ymm6 = D_k */

	/* Sum = D_i + D_j + D_k */
	vaddpd  %ymm2, %ymm4         /* ymm4 = D_i + D_j */
	vaddpd  %ymm4, %ymm6         /* ymm6 = sum */

	/* result = center + 0.125 * sum */
	vmulpd  %ymm15, %ymm6        /* ymm6 = 0.125 * sum */
	vaddpd  %ymm7, %ymm6         /* ymm6 = center + 0.125*sum */

	/* Store to dst */
	vmovupd %ymm6, (%r14,%rax)

	/* Advance k by 4 (32 bytes) */
	addq    $32, %rax
	jmp     .Lvecloop

.Lscalstart:
	/* Scalar loop: k from 1 to n-2 */
	movq    $8, %rax            /* k_byte = 8 */

.Lscallp:
	cmpq    %r9, %rax
	jge     .Lend_ij

	/* Load center */
	vmovupd (%r13,%rax), %xmm0   /* center */
	vmovupd (%r13,%rax), %xmm7   /* center copy */

	/* D_i */
	vmovupd (%rbp,%rax), %xmm1   /* i+1 */
	vmovupd (%r12,%rax), %xmm2   /* i-1 */
	vaddpd  %xmm1, %xmm2         /* xmm2 = (i+1)+(i-1) */
	vaddpd  %xmm0, %xmm0         /* xmm0 = 2*center */
	vsubpd  %xmm0, %xmm2         /* xmm2 = D_i */

	/* D_j */
	leaq    (%r13,%r15), %r11    /* j+1 base */
	vmovupd (%r11,%rax), %xmm3   /* j+1 */
	leaq    -(%r15,%r13), %r11   /* j-1 base */
	vmovupd (%r11,%rax), %xmm4   /* j-1 */
	vaddpd  %xmm3, %xmm4         /* xmm4 = (j+1)+(j-1) */
	vsubpd  %xmm0, %xmm4         /* xmm4 = D_j */

	/* D_k */
	vmovupd 8(%r13,%rax), %xmm5  /* k+1 */
	leaq    -8(%r13,%rax), %r11
	vmovupd (%r11), %xmm6        /* k-1 */
	vaddpd  %xmm5, %xmm6         /* xmm6 = (k+1)+(k-1) */
	vsubpd  %xmm0, %xmm6         /* xmm6 = D_k */

	/* Sum = D_i + D_j + D_k */
	vaddpd  %xmm2, %xmm4         /* xmm4 = D_i + D_j */
	vaddpd  %xmm4, %xmm6         /* xmm6 = sum */

	/* result = center + 0.125 * sum */
	vmovsd  0x3FBC000000000000(%rip), %xmm8
	vmulpd  %xmm8, %xmm6         /* xmm6 = 0.125 * sum */
	vaddpd  %xmm7, %xmm6         /* xmm6 = center + 0.125*sum */

	/* Store */
	vmovupd %xmm6, (%r14,%rax)

	addq    $8, %rax
	jmp     .Lscallp

.Lend_ij:
	/* Next j */
	incq    %rbx
	decq    %rsi
	cmpq    $0, %rsi
	jg      .Ljloop
	incq    %rsi
	jmp     .Lend_i

.Lend_i:
	/* Next i */
	incq    %r14
	decq    %rsi
	cmpq    $0, %rsi
	jg      .Liloop
	incq    %rsi

	/* Swap src and dst */
	xchgq   %rdx, %rcx
	decq    %rdi
	jg      .Lhstep

.Ldone:
	vzeroupper
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbp
	popq    %rbx
	ret

	.size heat3d, .-heat3d
