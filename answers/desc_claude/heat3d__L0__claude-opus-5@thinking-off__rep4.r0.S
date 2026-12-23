	.text
	.globl	heat3d
	.type	heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Each sweep computes, for every interior point,
#   out = 0.125*((up_i - 2c) + dn_i)
#       + 0.125*((up_j - 2c) + dn_j)
#       + 0.125*((up_k - 2c) + dn_k)
#       + c
# evaluated in exactly the same order/associativity as the C reference.
#
# The k (fastest) dimension is vectorised 4 doubles at a time with AVX,
# with a scalar remainder loop.

heat3d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$64, %rsp

	testq	%rdi, %rdi
	jle	.Ldone_all
	cmpq	$3, %rsi
	jl	.Ldone_all

	movq	%rdx, %r12			# src = A
	movq	%rcx, %r13			# dst = B
	leaq	(%rdi,%rdi), %r14		# sweeps = 2 * tsteps

	# ---- geometry constants (bytes) ----
	movq	%rsi, %rax
	shlq	$3, %rax			# n*8      (j stride)
	movq	%rax, 8(%rsp)
	movq	%rax, %r15
	imulq	%rsi, %rax			# n*n*8    (i stride)
	movq	%rax, 0(%rsp)

	movq	%rsi, %rcx
	decq	%rcx				# n-1
	movq	%rax, %rdx
	imulq	%rcx, %rdx			# (n-1)*n*n*8
	movq	%rdx, 16(%rsp)
	movq	%r15, %rdx
	imulq	%rcx, %rdx			# (n-1)*n*8
	movq	%rdx, 24(%rsp)

	movq	%rsi, %r11
	subq	$2, %r11			# inner count = n-2  (kept in r11)

	vbroadcastsd	.LC_two(%rip), %ymm13
	vbroadcastsd	.LC_eighth(%rip), %ymm14

# =====================================================================
#  one sweep: dst[interior] = stencil(src)
# =====================================================================
.Lsweep:
	movq	%r13, %r8
	subq	%r12, %r8			# r8 = dst - src (byte offset)
	movq	0(%rsp), %rbx			# +n*n*8
	movq	8(%rsp), %r15			# +n*8
	movq	%rbx, %rdx
	negq	%rdx				# -n*n*8
	movq	%r15, %rdi
	negq	%rdi				# -n*8

	leaq	(%r12,%rbx), %rbp		# pi -> src(1,0,0)
	movq	16(%rsp), %r9
	addq	%r12, %r9			# end of i loop

.Li_loop:
	cmpq	%r9, %rbp
	jae	.Li_done

	movq	%rbp, %r10
	addq	24(%rsp), %r10			# end of j loop
	leaq	(%rbp,%r15), %rsi		# pj -> src(i,1,0)

.Lj_loop:
	cmpq	%r10, %rsi
	jae	.Lj_done

	leaq	8(%rsi), %rax			# p -> src(i,j,1)
	movq	%r11, %rcx			# remaining k count
	cmpq	$4, %rcx
	jl	.Lktail

	.p2align 4
.Lkvec:
	vmovupd	(%rax), %ymm0			# c
	vmulpd	%ymm13, %ymm0, %ymm2		# 2*c

	vmovupd	(%rax,%rbx), %ymm1		# A(i+1,j,k)
	vsubpd	%ymm2, %ymm1, %ymm1
	vaddpd	(%rax,%rdx), %ymm1, %ymm1	# + A(i-1,j,k)
	vmulpd	%ymm14, %ymm1, %ymm1		# t1

	vmovupd	(%rax,%r15), %ymm3		# A(i,j+1,k)
	vsubpd	%ymm2, %ymm3, %ymm3
	vaddpd	(%rax,%rdi), %ymm3, %ymm3	# + A(i,j-1,k)
	vmulpd	%ymm14, %ymm3, %ymm3		# t2
	vaddpd	%ymm3, %ymm1, %ymm1		# t1 + t2

	vmovupd	8(%rax), %ymm4			# A(i,j,k+1)
	vsubpd	%ymm2, %ymm4, %ymm4
	vaddpd	-8(%rax), %ymm4, %ymm4		# + A(i,j,k-1)
	vmulpd	%ymm14, %ymm4, %ymm4		# t3
	vaddpd	%ymm4, %ymm1, %ymm1		# (t1+t2) + t3

	vaddpd	%ymm0, %ymm1, %ymm1		# + c
	vmovupd	%ymm1, (%rax,%r8)

	addq	$32, %rax
	subq	$4, %rcx
	cmpq	$4, %rcx
	jge	.Lkvec

.Lktail:
	testq	%rcx, %rcx
	jle	.Lj_next

	.p2align 4
.Lkscal:
	vmovsd	(%rax), %xmm0
	vmulsd	%xmm13, %xmm0, %xmm2

	vmovsd	(%rax,%rbx), %xmm1
	vsubsd	%xmm2, %xmm1, %xmm1
	vaddsd	(%rax,%rdx), %xmm1, %xmm1
	vmulsd	%xmm14, %xmm1, %xmm1

	vmovsd	(%rax,%r15), %xmm3
	vsubsd	%xmm2, %xmm3, %xmm3
	vaddsd	(%rax,%rdi), %xmm3, %xmm3
	vmulsd	%xmm14, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm1, %xmm1

	vmovsd	8(%rax), %xmm4
	vsubsd	%xmm2, %xmm4, %xmm4
	vaddsd	-8(%rax), %xmm4, %xmm4
	vmulsd	%xmm14, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm1, %xmm1

	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rax,%r8)

	addq	$8, %rax
	decq	%rcx
	jnz	.Lkscal

.Lj_next:
	addq	%r15, %rsi
	jmp	.Lj_loop

.Lj_done:
	addq	%rbx, %rbp
	jmp	.Li_loop

.Li_done:
	xchgq	%r12, %r13			# swap src/dst for next sweep
	decq	%r14
	jnz	.Lsweep

	vzeroupper
.Ldone_all:
	addq	$64, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	heat3d, .-heat3d

	.section	.rodata.cst8,"aM",@progbits,8
	.align	8
.LC_two:
	.quad	0x4000000000000000		# 2.0
.LC_eighth:
	.quad	0x3fc0000000000000		# 0.125

	.section	.note.GNU-stack,"",@progbits
