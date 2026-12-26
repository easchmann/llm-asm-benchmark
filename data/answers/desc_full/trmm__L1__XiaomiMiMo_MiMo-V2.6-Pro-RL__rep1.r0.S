/*
 * trmm(m, n, alpha, A, B)
 *   A : m x m, row-major, unit lower triangular (only A[k][i], k > i, used)
 *   B : m x n, row-major, both input and output
 *
 *   for i = 0 .. m-1:
 *       for j = 0 .. n-1:
 *           s = B[i][j]
 *           for k = i+1 .. m-1:  s += A[k][i] * B[k][j]
 *           B[i][j] = alpha * s
 *
 * Realization:
 *   For a fixed row i the columns are handled in blocks, so that the
 *   accumulating sum of the row B[i][*] stays in registers over all k.
 *     - blocks of 32 doubles -> 8 ymm accumulators
 *     - blocks of  4 doubles -> 1 ymm accumulator
 *     - remaining 0..3 columns -> scalar xmm accumulator
 *   The k loop runs upwards, and mul/add is used (no FMA), so the results
 *   are bit-identical to the straightforward scalar loop above.
 *
 * Register map
 *   r14 = m              r15 = n
 *   r12 = A base         r13 = B base
 *   rbp = im = 8*m  (A row stride / k stride in bytes)
 *   rbx = jb = 8*n  (B row stride in bytes)
 *   rdi = i              r8  = B + i*jb        (row i base)
 *                        r9  = A + 8*i         (column i base of A)
 *   r10 = A + 8*i + (i+1)*im   (pointer to A[i+1][i])
 *   r11 = r10 + (m-1-i)*im     (one past A[m-1][i])
 *   rsi = cursor along row i   rdx = cursor along row k
 *   rcx = cursor along A column i
 *   ymm15 / xmm15 = alpha (replicated in all lanes)
 */

	.file	"trmm.S"
	.text
	.globl	trmm
	.type	trmm, @function
trmm:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r14		# m
	movq	%rsi, %r15		# n
	movq	%rdx, %r12		# A
	movq	%rcx, %r13		# B

	vbroadcastsd	%xmm0, %ymm15	# alpha in all 4 lanes

	leaq	(,%r14,8), %rbp		# im = 8*m
	leaq	(,%r15,8), %rbx		# jb = 8*n

	movq	%r13, %r8		# row pointer = B + i*jb
	movq	%r12, %r9		# column pointer = A + 8*i
	xorl	%edi, %edi		# i = 0

	.p2align 4
.Lrow:
	cmpq	%r14, %rdi
	jge	.Ldone

	# r10 = A + 8*i + (i+1)*im  -> A[i+1][i]
	movq	%rdi, %r11
	incq	%r11
	imulq	%rbp, %r11
	addq	%r9, %r11
	movq	%r11, %r10
	# r11 = r10 + (m-1-i)*im    -> one past A[m-1][i]
	movq	%r14, %r11
	subq	%rdi, %r11
	decq	%r11
	imulq	%rbp, %r11
	addq	%r10, %r11

	movq	%r8, %rsi		# cursor along row i

	# ---------------- blocks of 32 doubles ----------------
	movq	%r15, %rax
	shrq	$5, %rax		# number of 32-double blocks
	jz	.Lb1_done
	.p2align 4
.Lb1:
	vmovupd	(%rsi),    %ymm0
	vmovupd	32(%rsi),  %ymm1
	vmovupd	64(%rsi),  %ymm2
	vmovupd	96(%rsi),  %ymm3
	vmovupd	128(%rsi), %ymm4
	vmovupd	160(%rsi), %ymm5
	vmovupd	192(%rsi), %ymm6
	vmovupd	224(%rsi), %ymm7

	movq	%r10, %rcx		# A column cursor
	leaq	(%rsi,%rbx), %rdx	# row k (k = i+1) cursor
	cmpq	%r11, %rcx
	je	.Lb1_store		# no k > i at all

	.p2align 4
.Lb1_k:
	vbroadcastsd	(%rcx), %ymm9
	vmulpd	(%rdx),    %ymm9, %ymm8
	vaddpd	%ymm8, %ymm0, %ymm0
	vmulpd	32(%rdx),  %ymm9, %ymm8
	vaddpd	%ymm8, %ymm1, %ymm1
	vmulpd	64(%rdx),  %ymm9, %ymm8
	vaddpd	%ymm8, %ymm2, %ymm2
	vmulpd	96(%rdx),  %ymm9, %ymm8
	vaddpd	%ymm8, %ymm3, %ymm3
	vmulpd	128(%rdx), %ymm9, %ymm8
	vaddpd	%ymm8, %ymm4, %ymm4
	vmulpd	160(%rdx), %ymm9, %ymm8
	vaddpd	%ymm8, %ymm5, %ymm5
	vmulpd	192(%rdx), %ymm9, %ymm8
	vaddpd	%ymm8, %ymm6, %ymm6
	vmulpd	224(%rdx), %ymm9, %ymm8
	vaddpd	%ymm8, %ymm7, %ymm7
	addq	%rbp, %rcx
	addq	%rbx, %rdx
	cmpq	%r11, %rcx
	jne	.Lb1_k

.Lb1_store:
	vmulpd	%ymm15, %ymm0, %ymm0
	vmulpd	%ymm15, %ymm1, %ymm1
	vmulpd	%ymm15, %ymm2, %ymm2
	vmulpd	%ymm15, %ymm3, %ymm3
	vmulpd	%ymm15, %ymm4, %ymm4
	vmulpd	%ymm15, %ymm5, %ymm5
	vmulpd	%ymm15, %ymm6, %ymm6
	vmulpd	%ymm15, %ymm7, %ymm7
	vmovupd	%ymm0, (%rsi)
	vmovupd	%ymm1, 32(%rsi)
	vmovupd	%ymm2, 64(%rsi)
	vmovupd	%ymm3, 96(%rsi)
	vmovupd	%ymm4, 128(%rsi)
	vmovupd	%ymm5, 160(%rsi)
	vmovupd	%ymm6, 192(%rsi)
	vmovupd	%ymm7, 224(%rsi)
	addq	$256, %rsi
	decq	%rax
	jnz	.Lb1
.Lb1_done:

	# ---------------- blocks of 4 doubles ----------------
	movq	%r15, %rax
	shrq	$2, %rax
	andq	$7, %rax		# (n/4) mod 8 remaining chunks
	jz	.Lb2_done
	.p2align 4
.Lb2:
	vmovupd	(%rsi), %ymm0
	movq	%r10, %rcx
	leaq	(%rsi,%rbx), %rdx
	cmpq	%r11, %rcx
	je	.Lb2_store
	.p2align 4
.Lb2_k:
	vbroadcastsd	(%rcx), %ymm9
	vmulpd	(%rdx), %ymm9, %ymm8
	vaddpd	%ymm8, %ymm0, %ymm0
	addq	%rbp, %rcx
	addq	%rbx, %rdx
	cmpq	%r11, %rcx
	jne	.Lb2_k
.Lb2_store:
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%rsi)
	addq	$32, %rsi
	decq	%rax
	jnz	.Lb2
.Lb2_done:

	# ---------------- remaining single columns ----------------
	movq	%r15, %rax
	andq	$3, %rax		# n mod 4 columns
	jz	.Lb3_done
	.p2align 4
.Lb3:
	vmovsd	(%rsi), %xmm0
	movq	%r10, %rcx
	leaq	(%rsi,%rbx), %rdx
	cmpq	%r11, %rcx
	je	.Lb3_store
	.p2align 4
.Lb3_k:
	vmovsd	(%rcx), %xmm9
	vmulsd	(%rdx), %xmm9, %xmm8
	vaddsd	%xmm8, %xmm0, %xmm0
	addq	%rbp, %rcx
	addq	%rbx, %rdx
	cmpq	%r11, %rcx
	jne	.Lb3_k
.Lb3_store:
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi)
	addq	$8, %rsi
	decq	%rax
	jnz	.Lb3
.Lb3_done:

	# next row of B / next column of A
	addq	%rbx, %r8
	addq	$8, %r9
	incq	%rdi
	jmp	.Lrow

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	trmm, .-trmm
	.section	.note.GNU-stack,"",@progbits
