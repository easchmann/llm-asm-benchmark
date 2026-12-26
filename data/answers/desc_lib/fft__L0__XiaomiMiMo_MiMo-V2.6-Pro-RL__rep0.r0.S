/* fft.S
 *
 * void fft(long n, const double *tw, const double *x, double *y);
 *
 * Radix-2 iterative DFT: bit-reversed copy of x into y, then
 * log2(n) butterfly stages.
 *
 * x86-64 SysV, GNU as (AT&T). Uses AVX (128-bit and 256-bit forms),
 * no calls, no AVX-512.
 */

	.file	"fft.S"
	.text
	.p2align 4
	.globl	fft
	.type	fft, @function
fft:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbx		/* rbx = n                    */
	movq	%rsi, %r12		/* r12 = tw                   */
	movq	%rdx, %r13		/* r13 = x  (running pointer) */
	movq	%rcx, %r14		/* r14 = y                    */

	/* -------------------------------------------------------- */
	/* 1. bit-reversed copy:  y[rev(i)] = x[i]                  */
	/*    rev(i+1) is obtained by clearing the leading 1s of    */
	/*    rev(i) and setting the first 0 below them.            */
	/*    r8  holds 16*rev(i) (byte offset)                     */
	/*    r11 holds 16*(n/2) (value of the most significant bit)*/
	/* -------------------------------------------------------- */
	movq	%rbx, %r11
	shrq	$1, %r11
	shlq	$4, %r11		/* r11 = 8*n = 16*(n/2)       */
	xorl	%r8d, %r8d		/* r8  = 16 * rev(i)          */
	xorl	%r9d, %r9d		/* r9  = i                    */
.Lrev:
	vmovups	(%r13), %xmm0		/* x[2i], x[2i+1]            */
	vmovups	%xmm0, (%r14,%r8)	/* y[2r], y[2r+1]            */
	addq	$16, %r13		/* x += 2 doubles             */

	movq	%r11, %r10		/* m = highest bit            */
.Lrev.step:
	testq	%r10, %r8
	jz	.Lrev.end
	xorq	%r10, %r8		/* clear leading 1            */
	shrq	$1, %r10
	jmp	.Lrev.step
.Lrev.end:
	xorq	%r10, %r8		/* set first 0 bit            */
	incq	%r9
	cmpq	%rbx, %r9
	jb	.Lrev

	cmpq	$2, %rbx
	jb	.Ldone			/* n == 1: already finished    */

	/* -------------------------------------------------------- */
	/* 2. stage len = 2  (half = 1, twiddle is always tw[0])     */
	/* ---                                                    -- */
	/* each 32-byte group holds one butterfly: a = c(2k),       */
	/* b = c(2k+1)                                             */
	/* -------------------------------------------------------- */
	vmovupd	(%r12), %xmm7		/* xmm7 = (wr, wi) = tw[0]   */
	vpermilpd $0, %xmm7, %xmm3	/* (wr, wr)                  */
	vpermilpd $3, %xmm7, %xmm4	/* (wi, wi)                  */
	movq	%rbx, %rdx
	shrq	$1, %rdx		/* n/2 butterflies           */
	xorl	%ecx, %ecx		/* byte offset               */
.Llen2:
	vmovups	16(%r14,%rcx), %xmm2	/* b = (b0, b1)              */
	vmovups	(%r14,%rcx), %xmm1	/* a = (a0, a1)              */
	vpermilpd $1, %xmm2, %xmm5	/* (b1, b0)                  */
	vmulpd	%xmm4, %xmm5, %xmm5	/* (wi*b1, wi*b0)            */
	vmulpd	%xmm3, %xmm2, %xmm2	/* (wr*b0, wr*b1)            */
	vaddsubpd %xmm5, %xmm2, %xmm2	/* t = (wr*b0-wi*b1, wr*b1+wi*b0) */
	vaddpd	%xmm2, %xmm1, %xmm0	/* a + t                     */
	vsubpd	%xmm2, %xmm1, %xmm6	/* a - t                     */
	vmovups	%xmm0, (%r14,%rcx)
	vmovups	%xmm6, 16(%r14,%rcx)
	addq	$32, %rcx
	decq	%rdx
	jnz	.Llen2

	/* -------------------------------------------------------- */
	/* 3. stages len = 4, 8, ..., n                             */
	/*                                                        */
	/* r15 = len, r10 = step = n/len (= #blocks),               */
	/* r13 = half = len/2, r9 = 16*step (twiddle stride),       */
	/* r11 = 8*len (distance a -> b), rbp = 16*s (block offset) */
	/*                                                        */
	/* per block: pairs of butterflies are processed at once    */
	/* -------------------------------------------------------- */
	movq	$4, %r15		/* len = 4                    */
	movq	%rbx, %r10
	shrq	$2, %r10		/* step = n/4                 */
.Lstage:
	cmpq	%rbx, %r15
	ja	.Ldone			/* len > n: all stages done    */
	movq	%r15, %r13
	shrq	$1, %r13		/* half = len/2               */
	movq	%r10, %r9
	shlq	$4, %r9			/* 16*step bytes per j        */
	movq	%r15, %r11
	shlq	$3, %r11		/* 8*len = 16*half bytes      */
	movq	%r10, %rdx		/* # blocks = step            */
	xorl	%ebp, %ebp		/* byte offset of s           */
.Lblock:
	leaq	(%r14,%rbp), %rsi	/* a base                     */
	leaq	(%rsi,%r11), %rdi	/* b base                     */
	movq	%r12, %r8		/* twiddle pointer            */
	movq	%r13, %rcx
	shrq	$1, %rcx		/* half/2 pairs               */
.Lpair:
	vmovupd	(%r8), %xmm0		/* tw[j*step]   = (wr0, wi0)  */
	vmovupd	(%r8,%r9), %xmm1	/* tw[(j+1)*step] = (wr1, wi1) */
	vinsertf128 $1, %xmm1, %ymm0, %ymm1	   /* (wr0,wi0,wr1,wi1) */
	vpermilpd $0, %ymm1, %ymm2	/* (wr0, wr0, wr1, wr1)      */
	vpermilpd $15, %ymm1, %ymm3	/* (wi0, wi0, wi1, wi1)      */
	vmovupd	(%rdi), %ymm4		/* (b0r, b0i, b1r, b1i)      */
	vpermilpd $5, %ymm4, %ymm5	/* (b0i, b0r, b1i, b1r)      */
	vmulpd	%ymm4, %ymm2, %ymm2	/* u = wr * b                */
	vmulpd	%ymm5, %ymm3, %ymm3	/* v = wi * swapped b        */
	vaddsubpd %ymm3, %ymm2, %ymm2	/* t = wr*b -/+ i*wi*b       */
	vmovupd	(%rsi), %ymm6		/* a                         */
	vaddpd	%ymm2, %ymm6, %ymm7	/* a + t                     */
	vsubpd	%ymm2, %ymm6, %ymm0	/* a - t                     */
	vmovupd	%ymm7, (%rsi)
	vmovupd	%ymm0, (%rdi)
	leaq	(%r8,%r9,2), %r8	/* tw += 2*step complexes    */
	addq	$32, %rsi		/* a += 2 complexes          */
	addq	$32, %rdi		/* b += 2 complexes          */
	decq	%rcx
	jnz	.Lpair

	movq	%r15, %rax		/* advance to the next block  */
	shlq	$4, %rax		/* 16*len bytes               */
	addq	%rax, %rbp
	decq	%rdx
	jnz	.Lblock

	shlq	$1, %r15		/* len *= 2                   */
	shrq	$1, %r10		/* step /= 2                  */
	jmp	.Lstage

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	fft, .-fft
	.section	.note.GNU-stack,"",@progbits
