.section .rodata
.align 32
const_0_2:
	.double 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
	push	%rbx
	push	%r12
	push	%r13

	/* rdi = tsteps, rsi = n, rdx = A, rcx = B */
	shl	$1, %rdi			/* half‑steps = 2 * tsteps */

	mov	%rsi, %r13
	dec	%r13				/* r13 = n‑1 */

	mov	%rsi, %rax
	sub	$2, %rax			/* n‑2 */
	and	$-4, %rax			/* (n‑2) & -4 */
	add	$1, %rax			/* rax = 1 + ((n‑2) & -4) */

	vbroadcastsd	const_0_2(%rip), %ymm15	/* ymm15 = 0.2 */

half_step_loop:
	/* pointers for first interior row (i = 1) */
	lea	(%rdx,%rsi,8), %r10		/* source row 1 */
	mov	%rdx, %rbx			/* source row 0 */
	lea	(%rdx,%rsi,8), %r12
	lea	(%r12,%rsi,8), %r12		/* source row 2 */
	lea	(%rcx,%rsi,8), %r11		/* dest   row 1 */
	mov	$1, %r8				/* row index i */

row_loop:
	mov	$1, %r9				/* column index j */

vector_loop:
	cmp	%rax, %r9
	jge	scalar_loop

	vmovupd	(%r10,%r9,8), %ymm0		/* center */
	vaddpd	-8(%r10,%r9,8), %ymm0, %ymm0	/* left   */
	vaddpd	8(%r10,%r9,8), %ymm0, %ymm0	/* right  */
	vaddpd	(%r12,%r9,8), %ymm0, %ymm0	/* down   */
	vaddpd	(%rbx,%r9,8), %ymm0, %ymm0	/* up     */
	vmulpd	%ymm15, %ymm0, %ymm0		/* *0.2   */
	vmovupd	%ymm0, (%r11,%r9,8)		/* store  */

	add	$4, %r9
	jmp	vector_loop

scalar_loop:
	cmp	%r13, %r9
	jge	next_row

	vmovsd	(%r10,%r9,8), %xmm0		/* center */
	vaddsd	-8(%r10,%r9,8), %xmm0, %xmm0	/* left   */
	vaddsd	8(%r10,%r9,8), %xmm0, %xmm0	/* right  */
	vaddsd	(%r12,%r9,8), %xmm0, %xmm0	/* down   */
	vaddsd	(%rbx,%r9,8), %xmm0, %xmm0	/* up     */
	vmulsd	%xmm15, %xmm0, %xmm0		/* *0.2   */
	vmovsd	%xmm0, (%r11,%r9,8)		/* store  */

	inc	%r9
	jmp	scalar_loop

next_row:
	lea	(%r10,%rsi,8), %r10		/* advance source row i   */
	lea	(%rbx,%rsi,8), %rbx		/* advance source row i-1 */
	lea	(%r12,%rsi,8), %r12		/* advance source row i+1 */
	lea	(%r11,%rsi,8), %r11		/* advance dest   row i   */

	inc	%r8
	cmp	%r13, %r8
	jl	row_loop

	/* swap source and destination for next half‑step */
	xchg	%rdx, %rcx

	dec	%rdi
	jnz	half_step_loop

	vzeroupper
	pop	%r13
	pop	%r12
	pop	%rbx
	ret

.size	jacobi2d, .-jacobi2d
