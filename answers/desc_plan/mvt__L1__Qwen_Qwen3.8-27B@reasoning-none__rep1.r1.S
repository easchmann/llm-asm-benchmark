	.text
	.globl mvt
	.type mvt, @function
	.code32

mvt:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Args:
	# %rdi: n
	# %rsi: x1
	# %rdx: x2
	# %rcx: y1
	# %r8:  y2
	# %r9:  A

	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = x1
	movq	%rdx, %r14		# r14 = x2
	movq	%rcx, %r15		# r15 = y1

	# We need to save y2 and A.
	# Allocate stack space.
	# 16 bytes for A, 16 bytes for y2, 32 bytes for temp buffer. Total 64.
	# Align stack to 16 bytes.
	subq	$64, %rsp
	
	movq	%r9, 0(%rsp)		# Save A
	movq	%r8, 8(%rsp)		# Save y2
	# 16(%rsp) to 48(%rsp) is temp buffer (32 bytes for ymm)

	# Phase 1: x1[i] += dot(A[i,:], y1)
	movq	%r12, %rcx		# i = 0
	cmpq	$0, %r12
	jle	.Lend_phase1

.Lp1_loop:
	# Compute A_row_start = A + i * n
	movq	0(%rsp), %rax		# rax = A
	movq	%rcx, %rdx
	imulq	%r12, %rdx		# rdx = i * n
	leaq	(%rax, %rdx, 8), %rdx	# rdx = A + i*n*8

	# Compute x1_elem = x1 + i
	leaq	(%r13, %rcx, 8), %r8	# r8 = x1 + i*8

	# Inner dot product
	vxorps	%ymm0, %ymm0, %ymm0
	movq	%r15, %rsi		# rsi = y1

	# Vector part: 4 elements at a time
	movq	%r12, %rax		# rax = n
	shrq	$2, %rax		# rax = n / 4
	# j goes from 0 to rax-1
	
	jmp	.Lp1_vec_check

.Lp1_vec_body:
	vmovupd	(%rdx), %ymm1
	vmovupd	(%rsi), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$32, %rdx		# A_ptr += 32
	addq	$32, %rsi		# y1_ptr += 32
	decq	%rax

.Lp1_vec_check:
	jg	.Lp1_vec_body

	# Tail part: remaining n % 4 elements
	movq	%r12, %rax		# rax = n
	andq	$3, %rax		# rax = n % 4

	jmp	.Lp1_tail_check

.Lp1_tail_body:
	vmovupd	(%rdx), %xmm1
	vmovupd	(%rsi), %xmm2
	vmulpd	%xmm2, %xmm1, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	addq	$8, %rdx
	addq	$8, %rsi
	decq	%rax

.Lp1_tail_check:
	jg	.Lp1_tail_body

	# Reduce ymm0 to scalar
	# Store ymm0 to stack
	vmovupd	%ymm0, 16(%rsp)
	movsd	16(%rsp), %xmm1
	movsd	24(%rsp), %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	movsd	32(%rsp), %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	movsd	40(%rsp), %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

	# x1[i] += sum
	vmovsd	(%r8), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%r8)

	incq	%rcx
	cmpq	%r12, %rcx
	jl	.Lp1_loop

.Lend_phase1:

	# Phase 2: x2[i] += dot(A[:,i], y2)
	movq	%r12, %rcx		# i = 0 (column index)
	cmpq	$0, %r12
	jle	.Lend_phase2

	# Precompute stride = n * 8
	movq	%r12, %rax
	salq	$3, %rax		# rax = n * 8
	movq	%rax, 56(%rsp)	# Store stride at 56(%rsp) to avoid overwriting temp buffer

.Lp2_loop:
	# i is in rcx
	vxorps	%ymm0, %ymm0, %ymm0
	
	movq	8(%rsp), %rsi		# rsi = y2
	movq	%r12, %rax		# rax = n (j goes 0 to n-1)
	
	# Base address for gather: A + i
	leaq	(0(%rsp)), %rbx	# rbx = A (reload from stack)
	leaq	(%rbx, %rcx, 8), %rbx	# rbx = A + i*8

	# j counter
	movq	%r12, %r8		# r8 = j remaining (n)
	
	# Vector part using gather
	# We need to build indices: [j*stride, (j+1)*stride, (j+2)*stride, (j+3)*stride]
	# But since stride is runtime, we compute them scalarly.
	# j_current = 0 initially, then increments by 4.
	
	movq	$0, %r9		# r9 = j_offset (current j)
	movq	56(%rsp), %r11	# r11 = stride

	jmp	.Lp2_vec_check

.Lp2_vec_body:
	# Compute 4 indices
	movq	%r9, %rax
	imulq	%r11, %rax		# rax = j*stride
	movq	%rax, %rdi		# rdi = idx0
	addq	%r11, %rax		# rax = (j+1)*stride
	movq	%rax, %rcx		# rcx = idx1 (clobbering i? No, i is in original rcx which is saved? 
	# Wait, i is in %rcx. We clobbered it!
	# We must save i.
	# Let's swap: Use %rbx for A_base, %rdi for idx, %r8 for j_rem, %r9 for j_cur.
	# We need 4 registers for indices or store to memory.
	# Let's store indices to memory and gather from there? No, gather takes a pointer to indices.
	# Indices are 64-bit.
	
	# Let's use a stack buffer for indices.
	# 16(%rsp) is used for reduction. Let's use 48(%rsp)?
	# 48(%rsp) to 56(%rsp) is 8 bytes. Need 32 bytes.
	# Let's use 0(%rsp) to 32(%rsp) for indices? But 0(%rsp) is A.
	# Let's allocate more stack space.
	# Current: 64 bytes.
	# 0: A
	# 8: y2
	# 16-48: temp buf (32)
	# 56: stride
	# We need 32 bytes for indices. Let's put them at 0(%rsp) after saving A?
	# Or just expand stack.
	# Let's expand stack to 96 bytes (add 32).
	# Actually, I can just compute the 4 addresses, store them to a vector in a ymm register, then gather?
	# No, gather needs a pointer to the index vector in memory.
	# So I must store the 4 indices in memory.
	# Let's use 16(%rsp) ... 48(%rsp) for indices, and move temp buffer to 64(%rsp)?
	# This is getting messy.
	
	# Alternative: Do Phase 2 with scalar loads.
	# Since n is variable and stride is large, cache performance might be similar or better with scalar if we are careful?
	# Or just use scalar loop for Phase 2 to keep it simple and correct.
	
	# Let's restart Phase 2 with scalar loop.
	
.Lp2_loop_scalar:
	vxorps	%ymm0, %ymm0, %ymm0
	movq	8(%rsp), %rsi		# rsi = y2
	movq	0(%rsp), %rdx		# rdx = A
	movq	%r12, %rax		# rax = n
	
	# r9 = j (0 to n-1)
	movq	$0, %r9
	jmp	.Lp2_inner_check

.Lp2_inner_body:
	# A[j][i] = A + (j*n + i)*8
	movq	%r9, %rax
	imulq	%r12, %rax
	addq	%rcx, %rax		# rax = j*n + i
	leaq	(%rdx, %rax, 8), %rax	# rax = &A[j][i]
	
	vmovsd	(%rax), %xmm1
	vmovsd	(%rsi), %xmm2
	vmulpd	%xmm2, %xmm1, %xmm1
	vaddpd	%xmm1, %ymm0, %ymm0
	
	incq	%r9
	addq	$8, %rsi

.Lp2_inner_check:
	cmpq	%r12, %r9
	jl	.Lp2_inner_body

	# Reduce ymm0
	vmovupd	%ymm0, 16(%rsp)
	movsd	16(%rsp), %xmm1
	movsd	24(%rsp), %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	movsd	32(%rsp), %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	movsd	40(%rsp), %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

	# x2[i] += sum
	leaq	(%r14, %rcx, 8), %rdx
	vmovsd	(%rdx), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx)

	incq	%rcx
	cmpq	%r12, %rcx
	jl	.Lp2_loop_scalar

.Lend_phase2:

	# Epilogue
	addq	$64, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	ret

	.size mvt, .-mvt
	.section .note.GNU-stack,"",@progbits
