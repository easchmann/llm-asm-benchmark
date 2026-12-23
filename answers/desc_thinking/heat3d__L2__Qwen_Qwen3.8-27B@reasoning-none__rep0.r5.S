	.file	"heat3d.S"
	.globl	heat3d
	.type	heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B

heat3d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r8
	pushq	%r9
	pushq	%r10
	pushq	%r11

	movq	%rdi, %r13		# r13 = tsteps
	movq	%rsi, %r12		# r12 = n
	movq	%rdx, %r14		# r14 = A pointer
	movq	%rcx, %r15		# r15 = B pointer

	# Precompute strides
	movq	%r12, %rbx
	imulq	%r12, %rbx		# rbx = n * n
	movq	%rbx, %r8
	imulq	$8, %r8		# r8 = n^2 * 8
	movq	%r12, %r9
	imulq	$8, %r9		# r9 = n * 8

	movq	$0, %r10		# step counter

.Lstep_loop:
	cmpq	%r13, %r10
	je	.Ldone_steps

	# Phase 1: B from A
	movq	$1, %r11		# i

.Li_p1:
	cmpq	%r12, %r11
	jge	.Li_p1_end

	movq	%r11, %rax
	imulq	%rbx, %rax
	imulq	$8, %rax		# rax = i * n^2 * 8

	movq	$1, %rdx		# j

.Lj_p1:
	cmpq	%r12, %rdx
	jge	.Lj_p1_end

	movq	%rdx, %rcx
	imulq	%r9, %rcx		# rcx = j * n * 8
	addq	%rax, %rcx		# rcx = (i*n^2 + j*n) * 8

	movq	$1, %r10		# k

.Lk_p1:
	cmpq	%r12, %r10
	jge	.Lk_p1_end

	# offset = rcx + k*8
	movq	%rcx, %rax
	leaq	(,%r10,8), %r11	# r11 = k*8
	addq	%r11, %rax		# rax = center offset

	movsd	(%r14,%rax,1), %xmm0

	movq	%rax, %rcx
	addq	%r8, %rcx
	movsd	(%r14,%rcx,1), %xmm1

	movq	%rax, %rcx
	subq	%r8, %rcx
	movsd	(%r14,%rcx,1), %xmm2

	movq	%rax, %rcx
	addq	%r9, %rcx
	movsd	(%r14,%rcx,1), %xmm3

	movq	%rax, %rcx
	subq	%r9, %rcx
	movsd	(%r14,%rcx,1), %xmm4

	movq	%rax, %rcx
	addq	$8, %rcx
	movsd	(%r14,%rcx,1), %xmm5

	movq	%rax, %rcx
	subq	$8, %rcx
	movsd	(%r14,%rcx,1), %xmm6

	movapd	%xmm0, %xmm7
	addpd	%xmm0, %xmm7

	addpd	%xmm2, %xmm1
	subpd	%xmm7, %xmm1

	addpd	%xmm4, %xmm3
	subpd	%xmm7, %xmm3

	addpd	%xmm6, %xmm5
	subpd	%xmm7, %xmm5

	addpd	%xmm3, %xmm1
	addpd	%xmm5, %xmm1

	mulsd	.LLC0, %xmm1
	addsd	%xmm0, %xmm1

	movsd	%xmm1, (%r15,%rax,1)

	addq	$1, %r10
	jmp	.Lk_p1

.Lk_p1_end:
	addq	$1, %rdx
	jmp	.Lj_p1

.Lj_p1_end:
	addq	$1, %r11
	jmp	.Li_p1

.Li_p1_end:
	# Phase 2: A from B
	movq	$1, %r11		# i

.Li_p2:
	cmpq	%r12, %r11
	jge	.Li_p2_end

	movq	%r11, %rax
	imulq	%rbx, %rax
	imulq	$8, %rax

	movq	$1, %rdx		# j

.Lj_p2:
	cmpq	%r12, %rdx
	jge	.Lj_p2_end

	movq	%rdx, %rcx
	imulq	%r9, %rcx
	addq	%rax, %rcx

	movq	$1, %r10		# k

.Lk_p2:
	cmpq	%r12, %r10
	jge	.Lk_p2_end

	movq	%rcx, %rax
	leaq	(,%r10,8), %r11
	addq	%r11, %rax

	movsd	(%r15,%rax,1), %xmm0

	movq	%rax, %rcx
	addq	%r8, %rcx
	movsd	(%r15,%rcx,1), %xmm1

	movq	%rax, %rcx
	subq	%r8, %rcx
	movsd	(%r15,%rcx,1), %xmm2

	movq	%rax, %rcx
	addq	%r9, %rcx
	movsd	(%r15,%rcx,1), %xmm3

	movq	%rax, %rcx
	subq	%r9, %rcx
	movsd	(%r15,%rcx,1), %xmm4

	movq	%rax, %rcx
	addq	$8, %rcx
	movsd	(%r15,%rcx,1), %xmm5

	movq	%rax, %rcx
	subq	$8, %rcx
	movsd	(%r15,%rcx,1), %xmm6

	movapd	%xmm0, %xmm7
	addpd	%xmm0, %xmm7

	addpd	%xmm2, %xmm1
	subpd	%xmm7, %xmm1

	addpd	%xmm4, %xmm3
	subpd	%xmm7, %xmm3

	addpd	%xmm6, %xmm5
	subpd	%xmm7, %xmm5

	addpd	%xmm3, %xmm1
	addpd	%xmm5, %xmm1

	mulsd	.LLC0, %xmm1
	addsd	%xmm0, %xmm1

	movsd	%xmm1, (%r14,%rax,1)

	addq	$1, %r10
	jmp	.Lk_p2

.Lk_p2_end:
	addq	$1, %rdx
	jmp	.Lj_p2

.Lj_p2_end:
	addq	$1, %r11
	jmp	.Li_p2

.Li_p2_end:
	addq	$1, %r10		# step counter
	jmp	.Lstep_loop

.Ldone_steps:
	popq	%r11
	popq	%r10
	popq	%r9
	popq	%r8
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.section	.rodata
	.align 8
.LLC0:
	.value	0x3fc0000000000000

	.section	.note.GNU-stack,"",@progbits
