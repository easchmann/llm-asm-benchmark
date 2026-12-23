	.text
	.globl jacobi2d
	.type jacobi2d, @function
jacobi2d:
	# SysV AMD64 args:
	#   %rdi = long tsteps
	#   %rsi = long n
	#   %rdx = double *A
	#   %rcx = double *B
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	subq $8, %rsp		# keep RSP 16-byte aligned

	movq %rdi, %r12		# tsteps
	movq %rsi, %r13		# n
	movq %rdx, %r14		# A
	movq %rcx, %r15		# B

	vmovsd .LC0(%rip), %xmm15	# 0.2

.Ltstep:
	testq %r12, %r12
	jle .Ldone

	# Pass 1: interior of B from A
	movq %r14, %rdi
	movq %r15, %rsi
	call .Lsweep

	# Pass 2: interior of A from B
	movq %r15, %rdi
	movq %r14, %rsi
	call .Lsweep

	decq %r12
	jmp .Ltstep

.Ldone:
	addq $8, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

# ---------------------------------------------------------------------------
# .Lsweep:
#   %rdi = src base
#   %rsi = dst base
#   %r13 = n
#   %xmm15 = 0.2
#
# For i = 1..n-2, j = 1..n-2:
#   dst[i*n+j] = 0.2 * ( src[i*n+j]   + src[i*n+j-1] + src[i*n+j+1]
#                        + src[(i-1)*n+j] + src[(i+1)*n+j] )
#
# Clobbers: %rax, %rbx, %rcx, %rdx, %r8, %r9, %r10, %r11, %xmm0
# Preserves: %r12-%r15 (not touched).
# ---------------------------------------------------------------------------
.Lsweep:
	movq %r13, %rax
	subq $2, %rax		# rax = n - 2 (last interior index)
	movq %r13, %r9
	shlq $3, %r9		# r9  = row stride in bytes = n*8

	movq $1, %r11		# r11 = i
.Li:
	cmpq %rax, %r11
	jg .Lsweep_done

	# Build row pointers for row i
	movq %r11, %r10
	imulq %r9, %r10		# r10 = i*n*8
	leaq (%rdi, %r10), %r10	# r10 = src mid row base
	leaq (%r10, %r9), %rcx	# rcx = src down row base
	movq %r10, %rdx
	subq %r9, %rdx		# rdx = src up row base
	movq %r11, %rbx
	imulq %r9, %rbx
	addq %rsi, %rbx		# rbx = dst row base

	movq $1, %r8		# r8 = j
.Lj:
	cmpq %rax, %r8
	jg .Lj_done

	vmovsd (%r10, %r8, 8), %xmm0		# mid[j]
	vaddsd -8(%r10, %r8, 8), %xmm0, %xmm0	# + mid[j-1]
	vaddsd  8(%r10, %r8, 8), %xmm0, %xmm0	# + mid[j+1]
	vaddsd (%rdx, %r8, 8), %xmm0, %xmm0	# + up[j]
	vaddsd (%rcx, %r8, 8), %xmm0, %xmm0	# + down[j]
	vmulsd %xmm15, %xmm0, %xmm0		# * 0.2
	vmovsd %xmm0, (%rbx, %r8, 8)		# store dst[j]

	incq %r8
	jmp .Lj
.Lj_done:

	incq %r11
	jmp .Li

.Lsweep_done:
	ret

	.section .rodata
	.align 8
.LC0:
	.double 0.2

	.section .note.GNU-stack,"",@progbits
