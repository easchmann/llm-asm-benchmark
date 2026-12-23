/* --------------------------------------------------------------------
 *  double nrm2(long n, const double *x);
 *
 *  GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
 *
 *    n -> %rdi,  x -> %rsi,  result -> %xmm0   (n >= 1)
 *
 *  Returns sqrt( x[0]^2 + ... + x[n-1]^2 ).
 *
 *  The computation is done with a power-of-two scaling (as in the
 *  reference BLAS dnrm2): the vector is first multiplied by 2^-k so
 *  that the largest entry becomes of order one, the squared scaled
 *  entries are summed and finally the square root is multiplied by
 *  2^k again.  Hence the intermediate sums can neither overflow nor
 *  underflow and the result is accurate in all normal cases.
 *
 *  Only SSE2/AVX/AVX2 instructions are used; no other function is
 *  called.
 * -------------------------------------------------------------------- */

	.text
	.globl	nrm2
	.type	nrm2, @function
	.p2align	4
nrm2:
	/* =================== pass 1 : amax = max |x[i]| ================= */

	vpxor		%ymm0, %ymm0, %ymm0	/* lane maxima, block A     */
	vpxor		%ymm1, %ymm1, %ymm1	/* lane maxima, block B     */
	vpxor		%ymm14, %ymm14, %ymm14	/* scalar tail maximum      */
	vpcmpeqd	%ymm15, %ymm15, %ymm15
	vpsllq		$63, %ymm15, %ymm15	/* ymm15 = 0x8000.. (sign)  */

	movq		%rsi, %r8		/* r8 = &x[0]               */
	movq		%rdi, %rcx
	andq		$7, %rcx		/* n % 8 leading elements   */
	jz		.Lp1_vec
.Lp1_head:
	vmovsd		(%rsi), %xmm2
	vandnpd		%xmm2, %xmm15, %xmm2	/* |x[i]|                   */
	vmaxsd		%xmm2, %xmm14, %xmm14
	addq		$8, %rsi
	decq		%rcx
	jnz		.Lp1_head

	.p2align	4
.Lp1_vec:
	movq		%rdi, %rcx
	shrq		$3, %rcx
	testq		%rcx, %rcx
	jz		.Lp1_reduce
	.p2align	4
.Lp1_loop:
	vmovupd		(%rsi), %ymm2
	vmovupd		32(%rsi), %ymm3
	vandnpd		%ymm2, %ymm15, %ymm2
	vandnpd		%ymm3, %ymm15, %ymm3
	vmaxpd		%ymm2, %ymm0, %ymm0
	vmaxpd		%ymm3, %ymm1, %ymm1
	addq		$64, %rsi
	decq		%rcx
	jnz		.Lp1_loop

.Lp1_reduce:
	vmaxpd		%ymm1, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm1
	vmaxpd		%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vmaxsd		%xmm1, %xmm0, %xmm0
	vmaxsd		%xmm14, %xmm0, %xmm0	/* %xmm0 = amax             */

	/* ============== power-of-two scaling factor ===================== */

	vmovq		%xmm0, %r9		/* bit pattern of amax      */
	movq		%r9, %rax
	shrq		$52, %rax
	andl		$0x7ff, %eax		/* biased exponent field    */
	jz		.Lsubnormal		/* 0 -> null or subnormal   */

	/* amax is normal:  e = %eax - 1023.
	   2^e has exponent field %eax exactly and the scale factor
	   m = 2^-e = 1/2^e is representable exactly as well.            */
	shlq		$52, %rax
	movq		%rax, %r11		/* r11 = bits of 2^e        */
	vmovq		%rax, %xmm6
	movabsq		$0x3ff0000000000000, %rdx	/* the double 1.0 */
	vmovq		%rdx, %xmm7
	vdivsd		%xmm6, %xmm7, %xmm5	/* m = 1.0 / 2^e            */
	jmp		.Lhave_scale

.Lsubnormal:
	testq		%r9, %r9
	jz		.Lzero			/* the whole vector is zero */
	bsrq		%r9, %rax		/* b = leading bit, 0..51   */
	/* Use 2^(1010-b) instead of 2^(1074-b) so that both the scale
	   and the back scale stay inside the normal range:
	       m   = 2^( 1010-b)   exponent field 2033-b
	       k   = 2^( b-1010)   exponent field   b+13                 */
	movl		$2033, %edx
	subl		%eax, %edx
	movq		%rdx, %rcx
	shlq		$52, %rcx
	vmovq		%rcx, %xmm5		/* m = 2^(1010-b)           */
	leal		13(%rax), %edx
	movq		%rdx, %rcx
	shlq		$52, %rcx
	movq		%rcx, %r11		/* 2^(b-1010)               */

.Lhave_scale:
	vmovddup	%xmm5, %xmm5
	vinsertf128	$1, %xmm5, %ymm5, %ymm5	/* broadcast m over 4 lanes */

	/* =============== pass 2 : s = sum (m*x[i])^2 =================== */

	movq		%r8, %rsi
	vpxor		%ymm6, %ymm6, %ymm6
	vpxor		%ymm7, %ymm7, %ymm7
	vpxor		%ymm8, %ymm8, %ymm8
	vpxor		%ymm9, %ymm9, %ymm9
	vpxor		%ymm13, %ymm13, %ymm13	/* scalar tail accumulator  */
	movq		%rdi, %rcx
	andq		$15, %rcx		/* n % 15 leading elements  */
	jz		.Lp2_vec
.Lp2_head:
	vmovsd		(%rsi), %xmm2
	vmulsd		%xmm5, %xmm2, %xmm2
	vmulsd		%xmm2, %xmm2, %xmm2
	vaddsd		%xmm2, %xmm13, %xmm13
	addq		$8, %rsi
	decq		%rcx
	jnz		.Lp2_head

	.p2align	4
.Lp2_vec:
	movq		%rdi, %rcx
	shrq		$4, %rcx
	testq		%rcx, %rcx
	jz		.Lp2_reduce
	.p2align	4
.Lp2_loop:
	vmovupd		(%rsi), %ymm2
	vmovupd		32(%rsi), %ymm3
	vmovupd		64(%rsi), %ymm4
	vmovupd		96(%rsi), %ymm10
	vmulpd		%ymm5, %ymm2, %ymm2
	vmulpd		%ymm5, %ymm3, %ymm3
	vmulpd		%ymm5, %ymm4, %ymm4
	vmulpd		%ymm5, %ymm10, %ymm10
	vmulpd		%ymm2, %ymm2, %ymm2
	vmulpd		%ymm3, %ymm3, %ymm3
	vmulpd		%ymm4, %ymm4, %ymm4
	vmulpd		%ymm10, %ymm10, %ymm10
	vaddpd		%ymm2, %ymm6, %ymm6
	vaddpd		%ymm3, %ymm7, %ymm7
	vaddpd		%ymm4, %ymm8, %ymm8
	vaddpd		%ymm10, %ymm9, %ymm9
	addq		$128, %rsi
	decq		%rcx
	jnz		.Lp2_loop

.Lp2_reduce:
	vaddpd		%ymm9, %ymm6, %ymm6
	vaddpd		%ymm8, %ymm7, %ymm7
	vaddpd		%ymm7, %ymm6, %ymm6
	vextractf128	$1, %ymm6, %xmm2
	vaddpd		%xmm2, %xmm6, %xmm6
	vunpckhpd	%xmm6, %xmm6, %xmm2
	vaddsd		%xmm2, %xmm6, %xmm6
	vaddsd		%xmm13, %xmm6, %xmm6	/* s = sum of scaled squares */
	vsqrtsd		%xmm6, %xmm6, %xmm6	/* sqrt(s)                    */
	vmovq		%r11, %xmm0
	vmulsd		%xmm6, %xmm0, %xmm0	/* sqrt(s) * 2^k              */
	vzeroupper
	ret

.Lzero:
	vpxor		%xmm0, %xmm0, %xmm0
	vzeroupper
	ret

	.size	nrm2, .-nrm2

	.section	.note.GNU-stack,"",@progbits
