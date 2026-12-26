	.text
	.globl heat3d
	.type heat3d, @function

heat3d:
	pushq   %rbx
	pushq   %rbp
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	/* Inputs: rdi=tsteps, rsi=n, rdx=A, rcx=B */
	movq    %rsi, %r8         /* r8 = n */
	movq    %rdx, %r12       /* r12 = A */
	movq    %rcx, %r13       /* r13 = B */
	movq    %rdi, %rdi       /* rdi = 2*tsteps */
	shlq    $1, %rdi
	cmpq    $0, %rdi
	jle     .Lexit

	/* r15 = 8*n, r9 = 8*n*n, r11 = n-1 */
	movq    %r8, %r15
	shlq    $3, %r15          /* r15 = 8*n */
	movq    %r15, %r9
	imulq   %r8, %r9          /* r9 = 8*n*n */
	leaq    -1(%r8), %r11     /* r11 = n-1 */

	vmovsd  .Lhalf, %xmm0
	vbroadcastss %xmm0, %ymm15

	movq    %r12, %rdx        /* rdx = src */
	movq    %r13, %rcx        /* rcx = dst */

.Lhstep:
	movq    $1, %r10          /* r10 = i */

.Liloop:
	movq    $1, %rbx          /* rbx = j */

.Ljloop:
	/* Compute byte offset: i*(8*n*n) + j*(8*n) */
	movq    %r10, %rax
	imulq   %r9, %rax         /* rax = i * 8nn */
	movq    %rbx, %r14
	imulq   %r15, %r14        /* r14 = j * 8n */
	addq    %rax, %r14        /* r14 = byte offset */

	/* Set up line pointers */
	movq    %r14, %r12        /* save offset */
	movq    %rdx, %rax
	addq    %r12, %rax        /* rax = center (src) */
	movq    %rcx, %r14
	addq    %r12, %r14        /* r14 = center (dst) */
	subq    %r9, %rbp         /* rbp = i-1 line */
	addq    %r9, %r13         /* r13 = i+1 line */  /* OVERWRITES B! */
