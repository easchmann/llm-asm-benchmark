	.file	"jacobi2d.S"
	.text
	.globl	jacobi2d
	.type	jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# Register use:
#   rax  : remaining phases (2*tsteps); each phase is one 5-point sweep
#   r8   : src base (A or B, swapped every phase)
#   r9   : dst base
#   r10  : S = n*8 (row stride in bytes)
#   r11  : -S
#   r12  : rows remaining (n-2)
#   r13  : src pointer at start of current row (column 0)
#   r14  : dst pointer at start of current row (column 0)
#   r15  : src pointer at current column j
#   rbx  : dst pointer at current column j
#   rcx  : columns remaining in current row
#   ymm15/xmm15 : broadcast constant 0.2

jacobi2d:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rax
	addq	%rax, %rax              # phases = 2*tsteps
	testq	%rax, %rax
	jle	.Ldone

	movq	%rdx, %r8               # src = A
	movq	%rcx, %r9               # dst = B
	movq	%rsi, %r10
	shlq	$3, %r10                # S = n*8
	movq	%r10, %r11
	negq	%r11                    # -S
	vbroadcastsd	.LC0(%rip), %ymm15

.Lphase:
	leaq	(%r8,%r10), %r13        # row 1 of src
	leaq	(%r9,%r10), %r14        # row 1 of dst
	leaq	-2(%rsi), %r12          # rows = n-2

.Lrow:
	leaq	8(%r13), %r15           # column 1
	leaq	8(%r14), %rbx
	leaq	-2(%rsi), %rcx          # columns = n-2

	cmpq	$4, %rcx
	jb	.Ltail

.Lvec:
	# sum = ((((c + l) + r) + down) + up), same order as the C code
	vmovupd	(%r15), %ymm0
	vaddpd	-8(%r15), %ymm0, %ymm0
	vaddpd	8(%r15), %ymm0, %ymm0
	vaddpd	(%r15,%r10), %ymm0, %ymm0
	vaddpd	(%r15,%r11), %ymm0, %ymm0
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%rbx)
	addq	$32, %r15
	addq	$32, %rbx
	subq	$4, %rcx
	cmpq	$4, %rcx
	jae	.Lvec

.Ltail:
	testq	%rcx, %rcx
	jz	.Lrowend

.Lscalar:
	vmovsd	(%r15), %xmm0
	vaddsd	-8(%r15), %xmm0, %xmm0
	vaddsd	8(%r15), %xmm0, %xmm0
	vaddsd	(%r15,%r10), %xmm0, %xmm0
	vaddsd	(%r15,%r11), %xmm0, %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%rbx)
	addq	$8, %r15
	addq	$8, %rbx
	decq	%rcx
	jnz	.Lscalar

.Lrowend:
	addq	%r10, %r13
	addq	%r10, %r14
	decq	%r12
	jnz	.Lrow

	# swap roles: next phase reads what this phase wrote
	xchgq	%r8, %r9
	decq	%rax
	jnz	.Lphase

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	jacobi2d, .-jacobi2d

	.section	.rodata
	.p2align	3
.LC0:
	.double	0.2

	.section	.note.GNU-stack,"",@progbits
