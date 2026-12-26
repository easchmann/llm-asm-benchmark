/*
 * gesummv -- computes, for every row i of the n x n matrices A and B:
 *
 *     tmp[i] = sum_j A[i*n+j] * x[j]
 *     y[i]   = alpha * tmp[i] + beta * sum_j B[i*n+j] * x[j]
 *
 * Reference C code:
 *   for (long i = 0; i < n; i++) {
 *       tmp[i] = 0.0; y[i] = 0.0;
 *       for (long j = 0; j < n; j++) {
 *           tmp[i] = A[i*n+j] * x[j] + tmp[i];
 *           y[i]   = B[i*n+j] * x[j] + y[i];
 *       }
 *       y[i] = alpha * tmp[i] + beta * y[i];
 *   }
 *
 * GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
 * Incoming registers:
 *   n -> %rdi   alpha -> %xmm0   beta -> %xmm1
 *   A -> %rsi   B -> %rdx        tmp -> %rcx
 *   x -> %r8    y -> %r9
 *
 * Uses only baseline x86-64 (SSE2) instructions, so it runs on every
 * x86-64 CPU without any feature dispatch.
 */

	.text
	.globl gesummv
	.type  gesummv, @function
	.p2align 5
gesummv:
	endbr64

	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	subq  $24, %rsp		/* keeps rsp 16-byte aligned; spill slots below */

	/* Keep n, x, and the advancing row/output pointers callee-saved. */
	movq  %rdi, %rbx	/* rbx = n */
	movq  %r8,  %r12	/* r12 = x */
	movq  %rsi, %r13	/* r13 = &A[0][0], advanced row by row */
	movq  %rdx, %r14	/* r14 = &B[0][0], advanced row by row */
	movq  %rcx, %rbp	/* rbp = &tmp[i] */
	movq  %r9,  %r15	/* r15 = &y[i]  */

	/* xmm0/xmm1 are needed as temporaries in the inner loop: spill them. */
	movsd %xmm0, (%rsp)	/* alpha */
	movsd %xmm1, 8(%rsp)	/* beta  */

	/* One-past-the-end row pointer: A + n*n doubles. */
	movq  %rbx, %rax
	imulq %rax, %rax	/* rax = n*n */
	leaq  (%r13,%rax,8), %rsi

	/* Number of elements handled by the 4-wide SIMD loop. */
	andq  $-4, %rdi		/* rdi = n & ~3 */

.Louter:
	cmpq  %rsi, %r13	/* all rows processed? */
	jae   .Ldone

	pxor  %xmm4, %xmm4	/* accA chain 0 */
	pxor  %xmm5, %xmm5	/* accA chain 1 */
	pxor  %xmm6, %xmm6	/* accB chain 0 */
	pxor  %xmm7, %xmm7	/* accB chain 1 */
	xorl  %r10d, %r10d	/* j = 0 */

	/* 4-wide main loop over j. */
	cmpq  %rdi, %r10
	jae   .Ltail

	.p2align 4
.Lsimd:
	movupd (%r12,%r10,8), %xmm2	/* { x[j],     x[j+1]     } */
	movupd 16(%r12,%r10,8), %xmm3	/* { x[j+2],   x[j+3]     } */
	movupd (%r13,%r10,8), %xmm0	/* { A[i][j],  A[i][j+1]  } */
	mulpd  %xmm2, %xmm0
	addpd  %xmm0, %xmm4
	movupd 16(%r13,%r10,8), %xmm0	/* { A[i][j+2],A[i][j+3]  } */
	mulpd  %xmm3, %xmm0
	addpd  %xmm0, %xmm5
	movupd (%r14,%r10,8), %xmm1	/* { B[i][j],  B[i][j+1]  } */
	mulpd  %xmm2, %xmm1
	addpd  %xmm1, %xmm6
	movupd 16(%r14,%r10,8), %xmm1	/* { B[i][j+2],B[i][j+3]  } */
	mulpd  %xmm3, %xmm1
	addpd  %xmm1, %xmm7
	addq   $4, %r10
	cmpq   %rdi, %r10
	jb     .Lsimd

	/* Scalar tail: handles the last n mod 4 (< 4) elements. */
.Ltail:
	cmpq  %rbx, %r10
	jae   .Lreduce
	movsd (%r12,%r10,8), %xmm2	/* x[j] */
	movsd (%r13,%r10,8), %xmm0	/* A[i][j] */
	mulsd %xmm2, %xmm0
	addsd %xmm0, %xmm4
	movsd (%r14,%r10,8), %xmm1	/* B[i][j] */
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm6
	incq  %r10
	jmp   .Ltail

.Lreduce:
	/* Horizontal reduction of the four partial sums. */
	addpd    %xmm5, %xmm4
	movapd   %xmm4, %xmm3
	unpckhpd %xmm4, %xmm3
	addsd    %xmm3, %xmm4		/* xmm4.l0 = sum(A[i][*] * x) */
	addpd    %xmm7, %xmm6
	movapd   %xmm6, %xmm5
	unpckhpd %xmm6, %xmm5
	addsd    %xmm5, %xmm6		/* xmm6.l0 = sum(B[i][*] * x) */

	/* tmp[i] = A-row dot product */
	movsd %xmm4, (%rbp)
	addq  $8, %rbp

	/* y[i] = alpha*tmp[i] + beta*(B-row dot product) */
	movsd  (%rsp), %xmm0		/* alpha */
	movapd %xmm4, %xmm3
	mulsd  %xmm0, %xmm3
	movsd  8(%rsp), %xmm1		/* beta */
	movapd %xmm6, %xmm5
	mulsd  %xmm1, %xmm5
	addsd  %xmm5, %xmm3
	movsd  %xmm3, (%r15)
	addq   $8, %r15

	/* Advance row pointers by one full row (n doubles). */
	leaq (%r13,%rbx,8), %r13
	leaq (%r14,%rbx,8), %r14
	jmp  .Louter

.Ldone:
	addq $24, %rsp
	popq  %r15
	popq  %r14
	popq  %r13
	popq  %r12
	popq  %rbp
	popq  %rbx
	ret

	.size gesummv, .-gesummv
	.section .note.GNU-stack,"",@progbits
