#include <sys/asm.h>

.text
.globl	gesummv
.type	gesummv,@function
gesummv:
	/* Registers at entry (System V AMD64 ABI):
	 *   rdi = n
	 *   rsi = A
	 *   rdx = B
	 *   rcx = tmp
	 *   r8  = x
	 *   r9  = y
	 *   xmm0 = alpha
	 *   xmm1 = beta
	 */

	/* rax = n & -4 (largest multiple of 4 <= n) */
	mov	%rdi, %rax
	and	$-4, %rax

	/* r10 = row index i, start at 0 */
	xor	%r10, %r10

row_loop:
	/* Clear vector accumulators for A and B */
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	/* r11 = column index j, start at 0 */
	xor	%r11, %r11

vector_loop:
	cmp	%rax, %r11
	jge	scalar_loop

	/* Load 4 elements of x */
	vmovupd	(%r8,%r11,8), %ymm4

	/* A part */
	vmovupd	(%rsi,%r11,8), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	/* B part */
	vmovupd	(%rdx,%r11,8), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3

	add	$4, %r11
	jmp	vector_loop

scalar_loop:
	cmp	%rdi, %r11
	jge	end_scalar

	/* Load scalar x[j] */
	vmovsd	(%r8,%r11,8), %xmm4

	/* A part */
	vmovsd	(%rsi,%r11,8), %xmm5
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2

	/* B part */
	vmovsd	(%rdx,%r11,8), %xmm5
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3

	inc	%r11
	jmp	scalar_loop

end_scalar:
	/* Reduce ymm2 (A accumulator) to scalar in xmm2 */
	vextractf128	$1, %ymm2, %xmm4
	vaddpd		%xmm4, %xmm2, %xmm2
	vhaddpd		%xmm2, %xmm2, %xmm2

	/* Reduce ymm3 (B accumulator) to scalar in xmm3 */
	vextractf128	$1, %ymm3, %xmm4
	vaddpd		%xmm4, %xmm3, %xmm3
	vhaddpd		%xmm3, %xmm3, %xmm3

	/* tmp[i] = sumA */
	vmovsd		%xmm2, (%rcx,%r10,8)

	/* y[i] = alpha * sumA + beta * sumB */
	vmulsd		%xmm0, %xmm2, %xmm4      /* alpha * sumA */
	vmulsd		%xmm1, %xmm3, %xmm5      /* beta  * sumB */
	vaddsd		%xmm5, %xmm4, %xmm4
	vmovsd		%xmm4, (%r9,%r10,8)

	/* Advance row pointers by n*8 bytes */
	lea		(%rsi,%rdi,8), %rsi
	lea		(%rdx,%rdi,8), %rdx

	/* Next row */
	inc		%r10
	cmp		%rdi, %r10
	jl		row_loop

	vzeroupper
	ret

.size	gesummv, .-gesummv
