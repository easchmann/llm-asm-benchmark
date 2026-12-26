/* jacobi1d: void jacobi1d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * for (t = 0; t < tsteps; t++) {
 *     for (i = 1; i < n-1; i++) B[i] = (A[i-1]+A[i]+A[i+1])/3.0;
 *     for (i = 1; i < n-1; i++) A[i] = (B[i-1]+B[i]+B[i+1])/3.0;
 * }
 *
 * Exact division by 3.0 is used (not multiplication by a reciprocal),
 * so results are bit-identical to the scalar C code.
 */

	.section .rodata
	.align 8
.LC3:
	.double 3.0

	.text
	.globl jacobi1d
	.type jacobi1d, @function
jacobi1d:
	test	%rdi, %rdi
	jle	.Lret			/* tsteps <= 0 : nothing to do */
	cmp	$3, %rsi
	jl	.Lret			/* n < 3 : no interior points   */

	mov	%rsi, %r10
	sub	$2, %r10		/* r10 = count = n-2 interior points */

	vbroadcastsd .LC3(%rip), %ymm3	/* ymm3 = {3.0,3.0,3.0,3.0} */

/* ---------------------------------------------------------------- */
.Ltloop:
	mov	%rdx, %r8		/* src = A */
	mov	%rcx, %r9		/* dst = B */
	mov	$2, %r11d		/* two sweeps per time step */

.Lphase:
	mov	%r10, %rax		/* remaining elements */
	mov	$8, %rsi		/* byte offset of element i = 1 */

	cmp	$8, %rax
	jl	.Lv4chk

	/* ---- 8 doubles per iteration ---- */
	.align 16
.Lv8:
	vmovupd	-8(%r8,%rsi), %ymm0
	vmovupd	(%r8,%rsi), %ymm1
	vmovupd	8(%r8,%rsi), %ymm2
	vmovupd	24(%r8,%rsi), %ymm4
	vmovupd	32(%r8,%rsi), %ymm5
	vmovupd	40(%r8,%rsi), %ymm6
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm6, %ymm4, %ymm4
	vdivpd	%ymm3, %ymm0, %ymm0
	vdivpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm0, (%r9,%rsi)
	vmovupd	%ymm4, 32(%r9,%rsi)
	add	$64, %rsi
	sub	$8, %rax
	cmp	$8, %rax
	jge	.Lv8

.Lv4chk:
	cmp	$4, %rax
	jl	.Ltail

	/* ---- 4 doubles ---- */
	vmovupd	-8(%r8,%rsi), %ymm0
	vmovupd	(%r8,%rsi), %ymm1
	vmovupd	8(%r8,%rsi), %ymm2
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vdivpd	%ymm3, %ymm0, %ymm0
	vmovupd	%ymm0, (%r9,%rsi)
	add	$32, %rsi
	sub	$4, %rax

.Ltail:
	test	%rax, %rax
	jle	.Lphase_end

	/* ---- scalar remainder ---- */
	.align 16
.Lscalar:
	vmovsd	-8(%r8,%rsi), %xmm0
	vaddsd	(%r8,%rsi), %xmm0, %xmm0
	vaddsd	8(%r8,%rsi), %xmm0, %xmm0
	vdivsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, (%r9,%rsi)
	add	$8, %rsi
	dec	%rax
	jnz	.Lscalar

.Lphase_end:
	xchg	%r8, %r9		/* swap src/dst for second sweep */
	dec	%r11
	jnz	.Lphase

	dec	%rdi
	jnz	.Ltloop

	vzeroupper
.Lret:
	ret
	.size jacobi1d, .-jacobi1d
	.section .note.GNU-stack,"",@progbits
