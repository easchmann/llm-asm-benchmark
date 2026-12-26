	.file	"jacobi2d.S"
	.text
	.globl	jacobi2d
	.type	jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Runs 2*tsteps stencil passes, swapping src/dst after each pass:
#   pass 1: B = 0.2*(A + neighbors)     pass 2: A = 0.2*(B + neighbors)
#
# Register allocation:
#   r8  = pass counter (2*tsteps)     r9  = row stride in bytes (8*n)
#   rbx = interior width (n-2)        r11 = vector column bound (n-5)
#   r10 = row counter                 rax = column index j
#   r12 = src row i-1                 r13 = src row i
#   r14 = src row i+1                 r15 = dst row i
#   rdx = current src base            rcx = current dst base
#   ymm7 = broadcast constant 0.2     ymm0 = stencil accumulator

jacobi2d:
	cmpq	$2, %rsi		# empty interior if n <= 2
	jle	.Lret
	leaq	(%rdi,%rdi), %r8	# r8 = 2*tsteps (number of passes)
	testq	%r8, %r8
	jle	.Lret

	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	leaq	0(,%rsi,8), %r9		# r9 = 8*n  (row stride in bytes)
	leaq	-2(%rsi), %rbx		# rbx = n-2 (interior width / scalar bound)
	leaq	-5(%rsi), %r11		# r11 = n-5 (vector column bound)
	vbroadcastsd	.LC0(%rip), %ymm7	# ymm7 = 0.2 in all four lanes

.Lpass:					# one full interior sweep per iteration
	movq	%rdx, %r12		# src row 0
	leaq	(%r12,%r9), %r13	# src row 1
	leaq	(%r12,%r9,2), %r14	# src row 2
	leaq	(%rcx,%r9), %r15	# dst row 1
	movq	%rbx, %r10		# r10 = n-2 rows to process

.Lrow:
	movl	$1, %eax		# j = 1

	cmpq	%r11, %rax		# vector loop runs while j <= n-5
	jg	.Lscalar_entry

.Lvec:					# process columns j..j+3
	vmovupd	(%r13,%rax,8), %ymm0	# center  (i, j)
	vaddpd	-8(%r13,%rax,8), %ymm0, %ymm0	# + left  (i, j-1)
	vaddpd	8(%r13,%rax,8), %ymm0, %ymm0	# + right (i, j+1)
	vaddpd	(%r14,%rax,8), %ymm0, %ymm0	# + down  (i+1, j)
	vaddpd	(%r12,%rax,8), %ymm0, %ymm0	# + up    (i-1, j)
	vmulpd	%ymm7, %ymm0, %ymm0		# * 0.2
	vmovupd	%ymm0, (%r15,%rax,8)		# store dst(i, j..j+3)
	addq	$4, %rax
	cmpq	%r11, %rax
	jle	.Lvec

.Lscalar_entry:
	cmpq	%rbx, %rax		# scalar loop runs while j <= n-2
	jg	.Lrowdone

.Lscalar:				# leftover columns (at most 3)
	vmovsd	(%r13,%rax,8), %xmm0
	vaddsd	-8(%r13,%rax,8), %xmm0, %xmm0
	vaddsd	8(%r13,%rax,8), %xmm0, %xmm0
	vaddsd	(%r14,%rax,8), %xmm0, %xmm0
	vaddsd	(%r12,%rax,8), %xmm0, %xmm0
	vmulsd	%xmm7, %xmm0, %xmm0
	vmovsd	%xmm0, (%r15,%rax,8)
	incq	%rax
	cmpq	%rbx, %rax
	jle	.Lscalar

.Lrowdone:
	addq	%r9, %r12		# advance all four row pointers
	addq	%r9, %r13
	addq	%r9, %r14
	addq	%r9, %r15
	decq	%r10
	jnz	.Lrow

	xchgq	%rdx, %rcx		# swap src/dst for the next pass
	decq	%r8
	jnz	.Lpass

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
.Lret:
	ret
	.size	jacobi2d, .-jacobi2d

	.section	.rodata
	.align 8
.LC0:
	.double	0.2

	.section	.note.GNU-stack,"",@progbits
