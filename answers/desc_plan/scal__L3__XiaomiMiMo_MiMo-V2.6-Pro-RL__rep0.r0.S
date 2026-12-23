/* scal: void scal(long n, double a, double *x)
 *
 * SysV AMD64:  rdi = n (long, n >= 1),  xmm0 = a (double),  rsi = x (double *)
 * Updates x[i] = a * x[i] for i = 0 .. n-1, in place.
 *
 * Bulk phase: floor(n/4) iterations of a 4-wide AVX multiply (32-byte stride).
 * Tail phase: (n mod 4) scalar multiplies (8-byte stride).
 * No callee-saved registers used, no stack traffic, no calls.
 */

	.file	"scal.S"
	.text
	.globl	scal
	.p2align 4,,15
	.type	scal, @function
scal:
	.cfi_startproc

	/* Defensive: n must be >= 1; return immediately on n <= 0. */
	testq	%rdi, %rdi
	jle	.Ldone

	/* Broadcast a into all four 64-bit lanes of ymm0.
	   Low lane of xmm0 still holds a, reused by the scalar tail. */
	vbroadcastsd	%xmm0, %ymm0

	/* Split n = 4*(n>>2) + (n&3):
	     %rcx = n >> 2   -> vector trip count
	     %rdi = n & 3    -> scalar tail trip count                */
	movq	%rdi, %rcx
	shrq	$2, %rcx
	andl	$3, %edi

	/* %rdx = running pointer, initialised to x (x stays in %rsi). */
	movq	%rsi, %rdx

	/* ---- vector phase: 4 doubles per iteration, 32-byte stride ---- */
	testq	%rcx, %rcx
	jz	.Ltail

	.p2align 4
.Lvec:
	vmovupd	(%rdx), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rdx)
	addq	$32, %rdx
	decq	%rcx
	jnz	.Lvec

	/* ---- scalar tail: 1 double per iteration, 8-byte stride ---- */
.Ltail:
	testq	%rdi, %rdi
	jz	.Ldone

.Lscalar:
	vmovsd	(%rdx), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx)
	addq	$8, %rdx
	decq	%rdi
	jnz	.Lscalar

.Ldone:
	/* Clear upper YMM lanes to avoid legacy-SSE transition penalties in the caller. */
	vzeroupper
	ret

	.cfi_endproc
	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
