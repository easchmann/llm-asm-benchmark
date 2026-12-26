/* jacobi2d in x86-64 / AT&T syntax, AVX (256-bit), System V ABI.

   void jacobi2d(long tsteps, long n, double *A, double *B)

   Registers:
     rdi = remaining half-steps (2 * tsteps)
     rsi = n
     rdx = source base of the current half-step, rcx = destination base
           (the two are swapped after every half-step, so no third temp)
     r8  = row index i        r9  = column index j
     r10 = source row i       rbx = source row i-1      r12 = source row i+1
     r11 = destination row i
     rax = 1 + ((n-2) & -4) in the vector loop, n-1 in the scalar/row tests
     ymm15 = 0.2 broadcast, ymm0..ymm2 / xmm0..xmm2 temporaries
   The row stride 8*n is needed only transiently (at half-step start and at
   row advance), so it lives in r9 / rax only at those points; no extra
   callee-saved register is required.
 */

	.text
	.globl	jacobi2d
	.type	jacobi2d, @function
jacobi2d:
	pushq	%rbx
	pushq	%r12

	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	leaq	(%rdi,%rdi), %rdi		# rdi = 2 * tsteps half-steps
	testq	%rdi, %rdi
	jz	.Ldone

	vbroadcastsd	.LC0(%rip), %ymm15	# 0.2 in all four lanes

.Lhalf:					# rdx = source, rcx = destination
	leaq	0(,%rsi,8), %r9			# transient: stride = 8 * n
	leaq	(%rdx,%r9), %r10		# source row i        (i = 1)
	movq	%rdx, %rbx			# source row i - 1
	leaq	(%rdx,%r9,2), %r12		# source row i + 1
	leaq	(%rcx,%r9), %r11		# destination row i
	movq	$1, %r8				# i = 1

.Lrow:
	movq	$1, %r9				# j = 1
	leaq	-2(%rsi), %rax			# n - 2
	andq	$-4, %rax
	incq	%rax				# rax = 1 + ((n - 2) & -4)

.Lvec:					# four interior columns per iteration
	cmpq	%rax, %r9
	jae	.Lvecdone

	vmovupd	(%r10,%r9,8), %ymm0		# centre  A[i][j .. j+3]
	vmovupd	-8(%r10,%r9,8), %ymm1		# left    A[i][j-1 ..]
	vmovupd	8(%r10,%r9,8), %ymm2		# right   A[i][j+1 ..]
	vaddpd	%ymm1, %ymm0, %ymm0		# centre + left
	vaddpd	%ymm2, %ymm0, %ymm0		#        + right
	vmovupd	(%r12,%r9,8), %ymm1		# row i + 1
	vaddpd	%ymm1, %ymm0, %ymm0		#        + down
	vmovupd	(%rbx,%r9,8), %ymm2		# row i - 1
	vaddpd	%ymm2, %ymm0, %ymm0		#        + up
	vmulpd	%ymm15, %ymm0, %ymm0		# sum * 0.2
	vmovupd	%ymm0, (%r11,%r9,8)		# B[i][j .. j+3]

	addq	$4, %r9
	jmp	.Lvec

.Lvecdone:
	leaq	-1(%rsi), %rax			# bound = n - 1 (also used for i)

.Lsca:					# remaining 0..3 columns, one at a time
	cmpq	%rax, %r9
	jae	.Lrowdone

	vmovsd	(%r10,%r9,8), %xmm0		# centre
	vmovsd	-8(%r10,%r9,8), %xmm1		# left
	vmovsd	8(%r10,%r9,8), %xmm2		# right
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm2, %xmm0, %xmm0
	vmovsd	(%r12,%r9,8), %xmm1		# row i + 1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%rbx,%r9,8), %xmm1		# row i - 1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%r9,8)

	incq	%r9
	jmp	.Lsca

.Lrowdone:
	incq	%r8				# next row
	leaq	0(,%rsi,8), %r9			# transient: stride = 8 * n
	addq	%r9, %rbx
	addq	%r9, %r10
	addq	%r9, %r11
	addq	%r9, %r12
	cmpq	%rax, %r8			# rax == n - 1
	jb	.Lrow

	xchgq	%rdx, %rcx			# next half-step: swap roles
	decq	%rdi
	jnz	.Lhalf

	vzeroupper

.Ldone:
	popq	%r12
	popq	%rbx
	ret
	.size	jacobi2d, .-jacobi2d

	.section	.rodata
	.align	8
.LC0:
	.double	0.2

	.section	.note.GNU-stack,"",@progbits
