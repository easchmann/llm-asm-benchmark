	.text
	.globl jacobi2d
	.p2align 4
jacobi2d:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r13		# tsteps
	movq	%rsi, %r14		# n
	movq	%rdx, %rbx		# A
	movq	%rcx, %r12		# B

	# row_bytes = n * 8
	movq	%r14, %r15
	shlq	$3, %r15		# r15 = n * 8

	vbroadcastsd	.LLC0(%rip), %ymm15

	# halfsteps = 2 * tsteps
	movq	%r13, %rdi
	shlq	$1, %rdi
	testq	%rdi, %rdi
	jle	.Ldone

	movq	%rbx, %rdx		# source = A
	movq	%r12, %rcx		# dest = B

.Lhalf:
	# row index i from 1 to n-2 (inclusive)
	movq	$1, %r10		# i

.Lrow:
	# r11 = source row i
	movq	%r10, %rax
	mulq	%r15
	addq	%rdx, %rax
	movq	%rax, %r11

	# r8 = j, starting at 1
	movq	$1, %r8

.Lvec:
	# process 4 columns at a time while j+3 < n-1, i.e. j+3 <= n-2, j <= n-5
	# equivalently j + 3 < n - 1  =>  j + 4 <= n - 1  =>  j <= n - 5
	# Let's use: if r8 + 3 >= r9 (where r9 = n-2) then stop vector part
	movq	%r8, %rax
	addq	$3, %rax
	cmpq	%r14, %rax		# rax = j+3, compare to n? We need j+3 < n-1 => j+3 <= n-2
	# Actually simpler: vector part handles j, j+1, j+2, j+3. Need all to be <= n-2.
	# So j+3 <= n-2  =>  j <= n-5.
	# Let's check: if j+3 > n-2, skip to scalar.
	movq	%r14, %rax
	subq	$5, %rax		# rax = n - 5
	cmpq	%rax, %r8
	jg	.Lscl

	# vector: 4 doubles at columns r8, r8+1, r8+2, r8+3
	shlq	$3, %r8		# r8 = column_offset_bytes
	leaq	(%r11,%r8,1), %rax	# &A[i][j]

	# centre
	vmovupd	(%rax), %ymm0
	# left: A[i][j-1] .. A[i][j+2] => offset -8
	leaq	-8(%rax), %r13
	vmovupd	(%r13), %ymm1
	# right: A[i][j+1] .. A[i][j+4] => offset +8
	leaq	16(%rax), %r13
	vmovupd	(%r13), %ymm2
	# below: A[i+1][j].. => r11 + r15 + r8
	movq	%r11, %r13
	addq	%r15, %r13
	addq	%r8, %r13
	vmovupd	(%r13), %ymm3
	# above: A[i-1][j].. => r11 - r15 + r8
	movq	%r11, %r13
	subq	%r15, %r13
	addq	%r8, %r13
	vmovupd	(%r13), %ymm4

	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm0, %ymm0
	vaddpd	%ymm4, %ymm0, %ymm0
	vmulpd	%ymm15, %ymm0, %ymm0

	# store to B[i][j]..
	movq	%r10, %r13
	mulq	%r15
	addq	%rcx, %r13
	addq	%r8, %r13
	vmovupd	%ymm0, (%r13)

	# advance j by 4
	movq	%r8, %rax
	shrq	$3, %rax
	addq	$4, %rax
	movq	%rax, %r8
	jmp	.Lvec

.Lscl:
	# scalar part: j from current r8 to n-2 (inclusive)
	movq	%r14, %rax
	subq	$2, %rax		# rax = n - 2, the last column index
	cmpq	%rax, %r8
	jg	.Lnext_row

.Lscl_it:
	# r8 = j
	movq	%r8, %rax
	shlq	$3, %rax		# byte offset
	leaq	(%r11,%rax,1), %r13	# &A[i][j]

	movsd	(%r13), %xmm0		# centre
	leaq	-8(%r13), %r14
	movsd	(%r14), %xmm1		# left
	leaq	16(%r13), %r14
	movsd	(%r14), %xmm2		# right

	# below: A[i+1][j]
	movq	%r11, %r14
	addq	%r15, %r14
	addq	%rax, %r14
	movsd	(%r14), %xmm3

	# above: A[i-1][j]
	movq	%r11, %r14
	subq	%r15, %r14
	addq	%rax, %r14
	movsd	(%r14), %xmm4

	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	addsd	%xmm3, %xmm0
	addsd	%xmm4, %xmm0
	mulsd	.LLC0(%rip), %xmm0

	# store to B[i][j]
	movq	%r10, %r14
	mulq	%r15
	addq	%rcx, %r14
	addq	%rax, %r14
	movsd	%xmm0, (%r14)

	incq	%r8
	cmpq	%rax, %r8		# compare j to n-2 (saved in rax)
	jle	.Lscl_it

.Lnext_row:
	incq	%r10
	movq	%r14, %rax
	subq	$2, %rax		# rax = n-2
	cmpq	%rax, %r10
	jle	.Lrow

	# swap source and destination
	xchgq	%rdx, %rcx

	decq	%rdi
	jg	.Lhalf

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.section .rodata
	.p2align 3
.LLC0:
	.long	0x3E4CCCCD, 0x3E4CCCCD
	.text
