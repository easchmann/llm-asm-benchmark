/* jacobi1d: 2*j -- 2 half-sweeps per timestep, A<->B alternation.
 *
 * System V: rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * For every half-step (i = 1 .. n-2):
 *      dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
 * computed as ((a+b)+c)/3.0 in IEEE double, exactly as the C expression
 * (left-to-right addition order, division by the exact constant 3.0).
 *
 * Interior width m = n-2:
 *      b = m >> 2   vector blocks of 4 outputs (AVX, 4 doubles)
 *      r = m & 3    scalar tail outputs (0..3)
 *
 * Vector block k (k = 0 .. b-1), outputs j = 4k+1 .. 4k+4:
 *   read  32 bytes at src + 32k       -> src[4k     .. 4k+3]
 *   read  32 bytes at src + 32k  + 8  -> src[4k+1   .. 4k+4]
 *   read  32 bytes at src + 32k + 16  -> src[4k+2   .. 4k+5]
 *   write 32 bytes at dst + 32k  + 8  -> dst[4k+1   .. 4k+4]
 *
 * Bounds: max written = 4b <= n-2  (dst[n-1] never written)
 *         max read    = 4b+1 <= n-1 (never reads past the array)
 * Scalar tail: j = 4b+1 .. n-2, reads src[j-1..j+1] (max n-1), writes dst[j].
 * Hence only dst[1..n-2]/src[1..n-2] are written; index 0 and n-1 stay fixed.
 *
 * No calls, no stack usage, no callee-saved registers, rsp untouched.
 */

	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

	.p2align 4
jacobi1d:
	testq	%rdi, %rdi		/* tsteps <= 0 -> return */
	jle	.Ldone
	cmpq	$2, %rsi		/* n <= 2 -> no interior points */
	jle	.Ldone

	/* ---- per-call constant setup (all runtime dependent) ---- */
	leaq	-2(%rsi), %rax		/* m = n - 2            */
	movq	%rax, %r8
	shrq	$2, %r8			/* b = m / 4  (blocks)  */
	andl	$3, %eax		/* zero-extends rax     */
	movq	%rax, %r9		/* r = m % 4  (tail)    */

	movabs	$0x4008000000000000, %rax	/* IEEE754 double 3.0 */
	vmovq	%rax, %xmm0
	vbroadcastsd	%xmm0, %ymm0	/* ymm0 = [3,3,3,3]; xmm0 low lane = 3.0 */

	movq	%rdx, %r10		/* src = A */
	movq	%rcx, %r11		/* dst = B */

	/* ==== t = 0 .. tsteps-1 : two half-steps each (A->B, B->A) ==== */
.Ltime:
	movl	$2, %esi		/* half-step counter (rsi no longer needed) */
.Lhalf:
	/* ---- one sweep: 1 .. n-2  from src into dst ---- */
	movq	%r10, %rax		/* read  ptr = &src[0]    */
	leaq	8(%r11), %rcx		/* write ptr = &dst[1]    */
	movq	%r8, %rdx		/* block counter = b      */
	testq	%rdx, %rdx
	jz	.Ltail

	.p2align 4
.Lvec:
	vmovupd	(%rax), %ymm1		/* L = src[4k  ..4k+3]    */
	vmovupd	8(%rax), %ymm2		/* M = src[4k+1..4k+4]    */
	vmovupd	16(%rax), %ymm3		/* R = src[4k+2..4k+5]    */
	vaddpd	%ymm2, %ymm1, %ymm4	/* (L + M)                */
	vaddpd	%ymm3, %ymm4, %ymm4	/* ((L + M) + R)          */
	vdivpd	%ymm0, %ymm4, %ymm4	/* / 3.0  (exact IEEE)    */
	vmovupd	%ymm4, (%rcx)		/* dst[4k+1..4k+4]        */
	addq	$32, %rax
	addq	$32, %rcx
	decq	%rdx
	jnz	.Lvec

	/* ---- scalar tail: j = 4b+1 .. n-2 (r <= 3 iterations) ---- */
.Ltail:
	movq	%r9, %rdx
	testq	%rdx, %rdx
	jz	.Lsweep

.Lscalar:
	vmovsd	(%rax), %xmm1		/* src[j-1]               */
	vmovsd	8(%rax), %xmm2		/* src[j]                 */
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	16(%rax), %xmm2		/* src[j+1]               */
	vaddsd	%xmm2, %xmm1, %xmm1
	vdivsd	%xmm0, %xmm1, %xmm1	/* / 3.0                  */
	vmovsd	%xmm1, (%rcx)		/* dst[j]                 */
	addq	$8, %rax
	addq	$8, %rcx
	decq	%rdx
	jnz	.Lscalar

.Lsweep:
	xchgq	%r10, %r11		/* swap src <-> dst       */
	decl	%esi
	jnz	.Lhalf
	decq	%rdi
	jnz	.Ltime

.Ldone:
	vzeroupper
	ret

	.size	jacobi1d, .-jacobi1d

	.section	.note.GNU-stack,"",@progbits
