	.text
	.p2align 4
	.globl	mm3
	.type	mm3, @function
mm3:

/* ----------------------------------------------------------------
   Register / memory map (System V AMD64)

   Incoming:
     %rdi = ni   %rsi = nj   %rdx = nk   %rcx = nl   %r8 = nm   %r9 = E
     8(%rsp_entry) = A    16 = B    24 = F    32 = C    40 = D    48 = G

   Callee-saved registers rbx, rbp, r12, r13, r14, r15 are pushed,
   so the stack arguments end up at
     56(%rsp) = A    64(%rsp) = B    72(%rsp) = F
     80(%rsp) = C    88(%rsp) = D    96(%rsp) = G

   Shared loop registers (X = Y * Z, X is p x q, Y is p x r, Z is r x q):
     %rbx = i   %rbp = k   %rax = j
     %r13 = running pointer to row i of X
     %r14 = running pointer to Y[i][k]
     %r15 = running pointer to row k of Z   %r12 = base of Z
     %r10 = q & -4   (number of columns handled by the vector loop)
     %ymm0 = broadcast of Y[i][k]   %ymm1,%ymm2 = temporaries
     %ymm3 = constant zero (used to initialise every row of X)
   ----------------------------------------------------------------
*/

	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

/* ================================================================
   E = A * B      (ni x nk) * (nk x nj) -> ni x nj
   p = ni (%rdi), r = nk (%rdx), q = nj (%rsi)
   X = E (%r9),   Y = A (56(%rsp)),  Z = B (64(%rsp))
   ================================================================ */
	movq	56(%rsp), %r14		/* Y = A (running pointer) */
	movq	64(%rsp), %r12		/* Z = B (base)            */
	movq	%r9, %r13		/* X = E (running pointer) */
	movq	%rsi, %r10
	andq	$-4, %r10		/* q & -4 = nj & -4        */
	vxorpd	%ymm3, %ymm3, %ymm3
	xorq	%rbx, %rbx		/* i = 0                   */

1:	cmpq	%rdi, %rbx		/* while (i < ni)          */
	jge	2f
	movq	%r12, %r15		/* start of the k-th row of Z */
	xorq	%rax, %rax		/* zero row i of E         */
3:	cmpq	%r10, %rax
	jge	4f
	vmovupd	%ymm3, (%r13,%rax,8)
	addq	$4, %rax
	jmp	3b
4:	cmpq	%rsi, %rax
	jge	5f
	movq	$0, (%r13,%rax,8)
	incq	%rax
	jmp	4b
5:	xorq	%rbp, %rbp		/* k = 0                   */
6:	cmpq	%rdx, %rbp		/* while (k < nk)          */
	jge	10f
	vbroadcastsd (%r14), %ymm0	/* ymm0 = A[i][k]          */
	xorq	%rax, %rax		/* j = 0                   */
7:	cmpq	%r10, %rax		/* vector part, 4 j's      */
	jge	8f
	vmulpd	(%r15,%rax,8), %ymm0, %ymm1
	vaddpd	(%r13,%rax,8), %ymm1, %ymm2
	vmovupd	%ymm2, (%r13,%rax,8)
	addq	$4, %rax
	jmp	7b
8:	cmpq	%rsi, %rax		/* scalar tail             */
	jge	9f
	vmulsd	(%r15,%rax,8), %xmm0, %xmm1
	vaddsd	(%r13,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%r13,%rax,8)
	incq	%rax
	jmp	8b
9:	addq	$8, %r14		/* next element of A's row */
	leaq	(%r15,%rsi,8), %r15	/* next row of B           */
	incq	%rbp
	jmp	6b
10:	leaq	(%r13,%rsi,8), %r13	/* next row of E           */
	incq	%rbx
	jmp	1b
2:

/* ================================================================
   F = C * D      (nj x nm) * (nm x nl) -> nj x nl
   p = nj (%rsi), r = nm (%r8), q = nl (%rcx)
   X = F (72(%rsp)), Y = C (80(%rsp)), Z = D (88(%rsp))
   ================================================================ */
	movq	80(%rsp), %r14		/* Y = C (running pointer) */
	movq	88(%rsp), %r12		/* Z = D (base)            */
	movq	72(%rsp), %r13		/* X = F (running pointer) */
	movq	%rcx, %r10
	andq	$-4, %r10		/* q & -4 = nl & -4        */
	vxorpd	%ymm3, %ymm3, %ymm3
	xorq	%rbx, %rbx		/* i = 0                   */

1:	cmpq	%rsi, %rbx		/* while (i < nj)          */
	jge	2f
	movq	%r12, %r15		/* start of the k-th row of Z */
	xorq	%rax, %rax		/* zero row i of F         */
3:	cmpq	%r10, %rax
	jge	4f
	vmovupd	%ymm3, (%r13,%rax,8)
	addq	$4, %rax
	jmp	3b
4:	cmpq	%rcx, %rax
	jge	5f
	movq	$0, (%r13,%rax,8)
	incq	%rax
	jmp	4b
5:	xorq	%rbp, %rbp		/* k = 0                   */
6:	cmpq	%r8, %rbp		/* while (k < nm)          */
	jge	10f
	vbroadcastsd (%r14), %ymm0	/* ymm0 = C[i][k]          */
	xorq	%rax, %rax		/* j = 0                   */
7:	cmpq	%r10, %rax
	jge	8f
	vmulpd	(%r15,%rax,8), %ymm0, %ymm1
	vaddpd	(%r13,%rax,8), %ymm1, %ymm2
	vmovupd	%ymm2, (%r13,%rax,8)
	addq	$4, %rax
	jmp	7b
8:	cmpq	%rcx, %rax
	jge	9f
	vmulsd	(%r15,%rax,8), %xmm0, %xmm1
	vaddsd	(%r13,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%r13,%rax,8)
	incq	%rax
	jmp	8b
9:	addq	$8, %r14		/* next element of C's row */
	leaq	(%r15,%rcx,8), %r15	/* next row of D           */
	incq	%rbp
	jmp	6b
10:	leaq	(%r13,%rcx,8), %r13	/* next row of F           */
	incq	%rbx
	jmp	1b
2:

/* ================================================================
   G = E * F      (ni x nj) * (nj x nl) -> ni x nl
   p = ni (%rdi), r = nj (%rsi), q = nl (%rcx)
   X = G (96(%rsp)), Y = E (%r9), Z = F (72(%rsp))
   ================================================================ */
	movq	%r9, %r14		/* Y = E (running pointer) */
	movq	72(%rsp), %r12		/* Z = F (base)            */
	movq	96(%rsp), %r13		/* X = G (running pointer) */
	movq	%rcx, %r10
	andq	$-4, %r10		/* q & -4 = nl & -4        */
	vxorpd	%ymm3, %ymm3, %ymm3
	xorq	%rbx, %rbx		/* i = 0                   */

1:	cmpq	%rdi, %rbx		/* while (i < ni)          */
	jge	2f
	movq	%r12, %r15		/* start of the k-th row of Z */
	xorq	%rax, %rax		/* zero row i of G         */
3:	cmpq	%r10, %rax
	jge	4f
	vmovupd	%ymm3, (%r13,%rax,8)
	addq	$4, %rax
	jmp	3b
4:	cmpq	%rcx, %rax
	jge	5f
	movq	$0, (%r13,%rax,8)
	incq	%rax
	jmp	4b
5:	xorq	%rbp, %rbp		/* k = 0                   */
6:	cmpq	%rsi, %rbp		/* while (k < nj)          */
	jge	10f
	vbroadcastsd (%r14), %ymm0	/* ymm0 = E[i][k]          */
	xorq	%rax, %rax		/* j = 0                   */
7:	cmpq	%r10, %rax
	jge	8f
	vmulpd	(%r15,%rax,8), %ymm0, %ymm1
	vaddpd	(%r13,%rax,8), %ymm1, %ymm2
	vmovupd	%ymm2, (%r13,%rax,8)
	addq	$4, %rax
	jmp	7b
8:	cmpq	%rcx, %rax
	jge	9f
	vmulsd	(%r15,%rax,8), %xmm0, %xmm1
	vaddsd	(%r13,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%r13,%rax,8)
	incq	%rax
	jmp	8b
9:	addq	$8, %r14		/* next element of E's row */
	leaq	(%r15,%rcx,8), %r15	/* next row of F           */
	incq	%rbp
	jmp	6b
10:	leaq	(%r13,%rcx,8), %r13	/* next row of G           */
	incq	%rbx
	jmp	1b
2:

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	mm3, .-mm3
	.section	.note.GNU-stack,"",@progbits
