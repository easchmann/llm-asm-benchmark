	.file	"bicg.S"
	.text

	.globl	bicg
	.type	bicg, @function

	.p2align 4
bicg:
	// System V AMD64 arguments:
	//   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
	//
	// Persistent registers during the whole function:
	//   rdi = m, rbx = n, rcx = s base, rdx = pointer to current row of A,
	//   r8  = q base, r9 = p base, r10 = r base, rsi = row index i
	//
	// Per row i we do simultaneously
	//   s[j] += A[i*m + j] * r[i]      (j = 0 .. m-1)
	//   q[i]  = sum_j A[i*m + j] * p[j]
	// so A is streamed exactly once and both outputs are produced in one pass.

	movq	8(%rsp), %r10			// r10 = r
	pushq	%rbx				// callee-saved, also realigns stack

	movq	%rsi, %rbx			// rbx = n

	// -----------------------------------------------------------------
	// s[0 .. m) = 0.0
	// -----------------------------------------------------------------
	movq	%rcx, %rax			// running pointer over s
	movq	%rdi, %r11			// elements still to clear
	vxorpd	%ymm0, %ymm0, %ymm0

.Lzero_vec:
	cmpq	$4, %r11
	jb	.Lzero_tail
	vmovupd	%ymm0, (%rax)
	addq	$32, %rax
	subq	$4, %r11
	jmp	.Lzero_vec

.Lzero_tail:
	testq	%r11, %r11
	jz	.Lzero_done
.Lzero_s:
	vmovsd	%xmm0, (%rax)
	addq	$8, %rax
	decq	%r11
	jnz	.Lzero_s

.Lzero_done:

	// -----------------------------------------------------------------
	// main loop over rows i = 0 .. n-1
	// -----------------------------------------------------------------
	xorq	%rsi, %rsi			// i = 0

	.p2align 4
.Lrow:
	cmpq	%rbx, %rsi
	jge	.Ldone

	vbroadcastsd	(%r10,%rsi,8), %ymm12	// r[i] in all 4 lanes
	vxorpd	%ymm10, %ymm10, %ymm10		// dot accumulator 0
	vxorpd	%ymm11, %ymm11, %ymm11		// dot accumulator 1
	vxorpd	%xmm13, %xmm13, %xmm13		// scalar tail dot accumulator

	xorq	%rax, %rax			// j = 0
	movq	%rdi, %r11			// vector chunk end = m & ~7
	andq	$-8, %r11
	cmpq	%r11, %rax
	jge	.Ltail				// m < 8 -> only scalar part

	.p2align 4
.Lvec:
	vmovupd	(%rdx,%rax,8), %ymm0		// A row, chunk 0
	vmovupd	(%r9,%rax,8), %ymm1		// p, chunk 0
	vmovupd	(%rcx,%rax,8), %ymm2		// s, chunk 0
	vmulpd	%ymm12, %ymm0, %ymm3		// row * r[i]
	vaddpd	%ymm2, %ymm3, %ymm3		// + s
	vmovupd	%ymm3, (%rcx,%rax,8)		// store s
	vmulpd	%ymm1, %ymm0, %ymm4		// row * p
	vaddpd	%ymm10, %ymm4, %ymm10		// accumulate dot

	vmovupd	32(%rdx,%rax,8), %ymm5		// A row, chunk 1
	vmovupd	32(%r9,%rax,8), %ymm6		// p, chunk 1
	vmovupd	32(%rcx,%rax,8), %ymm7		// s, chunk 1
	vmulpd	%ymm12, %ymm5, %ymm8
	vaddpd	%ymm7, %ymm8, %ymm8
	vmovupd	%ymm8, 32(%rcx,%rax,8)
	vmulpd	%ymm6, %ymm5, %ymm9
	vaddpd	%ymm11, %ymm9, %ymm11

	addq	$8, %rax
	cmpq	%r11, %rax
	jb	.Lvec

.Ltail:
	// remainder of the row: at most 7 elements
	cmpq	%rdi, %rax
	jge	.Lreduce
.Lsca:
	vmovsd	(%rdx,%rax,8), %xmm0		// A row[j]
	vmovsd	(%rcx,%rax,8), %xmm1		// s[j]
	vmulsd	%xmm12, %xmm0, %xmm2		// * r[i]
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rcx,%rax,8)
	vmulsd	(%r9,%rax,8), %xmm0, %xmm3	// p[j] * row
	vaddsd	%xmm13, %xmm3, %xmm13
	incq	%rax
	cmpq	%rdi, %rax
	jl	.Lsca

.Lreduce:
	// horizontal reduction of the dot product, store q[i]
	vaddpd	%ymm11, %ymm10, %ymm10
	vextractf128	$1, %ymm10, %xmm14
	vaddpd	%xmm14, %xmm10, %xmm14		// 2 partials
	vunpckhpd	%xmm14, %xmm14, %xmm15
	vaddsd	%xmm15, %xmm14, %xmm14		// sum of lanes
	vaddsd	%xmm13, %xmm14, %xmm14		// + scalar tail
	vmovsd	%xmm14, (%r8,%rsi,8)		// q[i]

	leaq	(%rdx,%rdi,8), %rdx		// advance to next row of A
	incq	%rsi
	jmp	.Lrow

.Ldone:
	vzeroupper
	popq	%rbx
	ret

	.size	bicg, .-bicg

	.section .note.GNU-stack,"",@progbits
