/* prefix_sum(n, a, out) — x86-64, System V, GNU assembler (AT&T)
 *
 * Computes the inclusive prefix sum of `a` into `out`.
 *
 * Strategy: streaming vector scan.  Array is processed in chunks of 4 longs
 * (AVX2, 256 bit).  For every chunk we do an in-register inclusive scan,
 * add the carried running total (broadcast in all lanes), store the chunk,
 * and extract the new total from the top lane of the chunk with a single
 * vpermq.  The remaining n%4 elements are finished by a scalar loop seeded
 * with the carried total.
 *
 * A CPUID/XGETBV check picks the AVX2 path or a pure scalar fallback, so the
 * routine stays correct on any x86-64 machine.  Leaf function w.r.t. memory:
 * no calls, no stack frame.
 */

	.text
	.globl	prefix_sum
	.type	prefix_sum, @function

	.p2align 5
prefix_sum:
	/* System V arguments:  rdi = n,  rsi = a,  rdx = out */
	pushq	%rbx			/* cpuid destroys rbx                        */
	movq	%rdx, %r10		/* rdx is destroyed by cpuid / xgetbv       */

	/* ---- feature detection: AVX2 and OS support for XMM/YMM state ---- */
	movl	$1, %eax
	cpuid
	cmpl	$7, %eax		/* is leaf 7 present? else no AVX2 flag     */
	jb	.Lno_avx
	andl	$0x18000000, %ecx	/* ECX.27 OSXSAVE | ECX.28 AVX              */
	cmpl	$0x18000000, %ecx
	jne	.Lno_avx
	xorl	%ecx, %ecx
	xgetbv
	andl	$6, %eax		/* XMM | YMM state enabled                  */
	cmpl	$6, %eax
	jne	.Lno_avx
	movl	$7, %eax
	xorl	%ecx, %ecx
	cpuid
	testl	$0x20, %ebx		/* EBX.5 = AVX2                             */
	je	.Lno_avx

	/* ============================== AVX2 path ============================== */
	movq	%r10, %rdx		/* restore out                              */
	movq	%rdi, %r9
	shrq	$2, %r9			/* r9 = n / 4   (number of 4-element chunks)*/
	andq	$3, %rdi		/* rdi = n % 4                              */
	movq	%rdi, %r8		/* r8 = tail count                          */

	vpxor	%ymm4, %ymm4, %ymm4	/* acc = 0 (all lanes hold the running sum) */
	testq	%r9, %r9
	je	.Ltail			/* n < 4: everything is done scalar         */

	.p2align 5
.Lchunk:
	/* x = [x0,x1,x2,x3], lane 0 = lowest address                          */
	vmovdqu	(%rsi), %ymm0
	/* s = [0,x0,0,x2]  (shift right 8 bytes inside each 128-bit half)    */
	vpsrldq	$8, %ymm0, %ymm1
	/* u = [x0, x0+x1, x2, x2+x3]                                          */
	vpaddq	%ymm1, %ymm0, %ymm2
	/* w = [0,0, x0, x0+x1] : low half zeroed, high half = low of u        */
	vperm2i128 $0x08, %ymm2, %ymm2, %ymm3
	/* z = [0,0, x0+x1, x0+x1]                                             */
	vpermq	$0xF0, %ymm3, %ymm3
	/* r = [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3]  (in-register scan)         */
	vpaddq	%ymm3, %ymm2, %ymm0
	/* add carried running total S (all lanes of ymm4 equal S)            */
	vpaddq	%ymm4, %ymm0, %ymm0
	vmovdqu	%ymm0, (%rdx)
	/* new carry: every lane = top lane = S + sum(chunk)                  */
	vpermq	$0xFF, %ymm0, %ymm4

	prefetcht0 256(%rsi)
	prefetcht0 256(%rdx)

	addq	$32, %rsi
	addq	$32, %rdx
	decq	%r9
	jne	.Lchunk

	/* --------------------------- scalar tail --------------------------- */
.Ltail:
	testq	%r8, %r8
	jz	.Lavx_done
	vmovq	%xmm4, %rax		/* acc = running total so far               */
.Ltail_loop:
	addq	(%rsi), %rax
	movq	%rax, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%r8
	jne	.Ltail_loop

.Lavx_done:
	vzeroupper
	popq	%rbx
	ret

	/* ============================ scalar fallback ========================= */
	.p2align 4
.Lno_avx:
	movq	%r10, %rdx		/* restore out                              */
	movq	%rdi, %r8		/* count = n                                */
	xorl	%eax, %eax		/* acc = 0                                  */
	testq	%r8, %r8
	jz	.Lscalar_done
.Lscalar_loop:
	addq	(%rsi), %rax
	movq	%rax, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%r8
	jne	.Lscalar_loop
.Lscalar_done:
	popq	%rbx
	ret

	.size	prefix_sum, .-prefix_sum
	.section	.note.GNU-stack,"",@progbits
