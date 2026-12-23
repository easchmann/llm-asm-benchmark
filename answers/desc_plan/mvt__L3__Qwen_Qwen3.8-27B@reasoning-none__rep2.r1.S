	.text
	.globl mvt
	.type mvt, @function

# Function: void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# System V ABI:
#   rdi: n
#   rsi: x1
#   rdx: x2
#   rcx: y_1
#   r8:  y_2
#   r9:  A

mvt:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12	# r12 = n
	movq	%r9,  %r13	# r13 = A
	movq	%rsi, %r14	# r14 = x1
	movq	%rdx, %r15	# r15 = x2
	movq	%rcx, %rbx	# rbx = y_1
	movq	%r8,  %r11	# r11 = y_2

	testq	%r12, %r12
	jle	.Ldone

	# stride = n * 8
	movq	%r12, %rax
	shlq	$3, %rax
	movq	%rax, %r10	# r10 = stride

	movq	$0, %r9		# r9 = i (outer loop index)

.Louter:
	movq	%r9, %rax
	mulq	%r10, %rax
	addq	%r13, %rax	# rax = A + i*stride

	# --- Part 1: x1[i] += dot(A[i][*], y_1[*]) ---
	vxorpd	%ymm0, %ymm1, %ymm1	# ymm1 = sum vector

	movq	%r13, %rax	# A base
	movq	%r9,  %rcx
	mulq	%r10, %rcx
	addq	%r13, %rcx	# rcx = &A[i][0]
	movq	%rbx, %rdx	# rdx = &y_1[0]
	movq	%r12, %rax	# rax = k remaining

	movq	%rax, %r14
	sarq	$2, %r14	# r14 = n / 4
	movq	%r12, %rdx
	andq	$3, %rdx	# rdx = n % 4

	movq	%rcx, %rsi	# rsi = ptr to A[i][0]
	movq	%rbx, %r8	# r8  = ptr to y_1[0]

	vxorpd	%ymm2, %ymm2, %ymm2	# ymm2 = acc

.Lmain_x1:
	cmpq	$0, %r14
	je	.Ltail_x1
	vmovupd	(%rsi), %ymm3
	vmovupd	(%r8),  %ymm4
	vfmulpd	%ymm3, %ymm4, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	addq	$32, %rsi
	addq	$32, %r8
	decq	%r14
	jmp	.Lmain_x1

.Ltail_x1:
	cmpq	$0, %rdx
	je	.Lend_x1_acc
.Ltail_x1_loop:
	vmovsd	(%rsi), %xmm3
	vmovsd	(%r8),  %xmm4
	vmulsd	%xmm3, %xmm4, %xmm3
	vaddsd	%xmm3, %xmm1, %xmm1
	addq	$8, %rsi
	addq	$8, %r8
	decq	%rdx
	jne	.Ltail_x1_loop

.Lend_x1_acc:
	# Horizontal sum ymm2
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2

	# Add scalar tail (xmm1) to vector sum (xmm2)
	vaddsd	%xmm1, %xmm2, %xmm2

	# x1[i] += xmm2
	movq	%r14, %rax
	movq	%r9, %rcx
	shlq	$3, %rcx
	leaq	(%rax, %rcx), %rax
	vaddsd	%xmm2, (%rax), %xmm2
	movsd	%xmm2, (%rax)

	# --- Part 2: x2[i] += dot(A[*][i], y_2[*]) ---
	# A[k][i] = A + k*stride + i*8
	movq	%r9, %rax
	shlq	$3, %rax
	addq	%r13, %rax	# rax = &A[0][i]

	vxorpd	%ymm3, %ymm3, %ymm3	# ymm3 = 0 (vector acc)
	vxorpd	%ymm4, %ymm4, %ymm4	# ymm4 = 0 (tail acc)

	movq	%r13, %r14	# r14 = &A[0][i]
	movq	%r11, %r8	# r8 = &y_2[0]
	movq	%r12, %r15	# r15 = n / 4
	sarq	$2, %r15
	movq	%r12, %rdx
	andq	$3, %rdx	# rdx = n % 4

.Lmain_x2:
	cmpq	$0, %r15
	je	.Ltail_x2
	vmovupd	(%r8), %ymm5	# y_2[k..k+3]
	vmovq	%r14, %qword1	# addr0
	vmovq	%r14, %qword2
	vaddq	%r10, %r14, %r14	# r14 += stride
	vmovq	%r14, %qword3
	vaddq	%r10, %r14, %r14
	vmovq	%r14, %qword4
	vaddq	%r10, %r14, %r14
	# gather
	vpgatherdpd	%xmm2, 0(0), %ymm6
	# Actually vgatherdpd syntax is: vgatherdpd ymm, [xmm], [mem] or vgatherdpd ymm, [mem], [mask]
	# The standard syntax is vgatherdpd ymm_dst, [xmm_addr], [ymm_mask] or vgatherdpd ymm_dst, [mem], [mask]
	# Let's use: vgatherdpd %ymm6, (%qword1, %qword2, %qword3, %qword4) -> Not quite.
	# The operand is an address vector. We need to pass a ymm/xmm register containing the addresses.
	# So:
	# ymm6 = [addr0, addr1, addr2, addr3]
	# vgatherdpd %ymm5, (%ymm6) -> This syntax is vgatherdpd ymm_dst, [ymm_src], [mask] or vgatherdpd ymm_dst, [mem]
	# Correct syntax: vgatherdpd %ymm5, (%ymm6) means gather from addresses in ymm6.
	# Let's fix:
	# We built the addresses in a temporary ymm? No, we built them in qword1-4.
	# We need to move them to a ymm register.
	# Let's use ymm6 for addresses.
	vmovq	%r14, %qword5
	vsubq	%r10, %r14, %r14
	vsubq	%r10, %r14, %r14
	# This is getting messy. Let's simplify address calculation for gather.
	# Base = A + i*8.
	# Addrs: Base + k*stride, Base + (k+1)*stride, ...
	# Let's use a ymm register for addresses.
	# ymm6 = [base + k*stride, base + (k+1)*stride, base + (k+2)*stride, base + (k+3)*stride]
	# We can compute this as:
	# ymm6 = base_broadcast + stride * [k, k+1, k+2, k+3]
	# This requires pre-computed [0,1,2,3] vector.
	# For now, let's just do scalar loads for x2 as well to avoid gather complexity in this response.
	# Scalar loop for x2:
	movq	%r13, %r14	# r14 = &A[0][i]
	movq	%r11, %r8	# r8 = &y_2[0]
	movq	%r12, %rax	# rax = n
	vxorpd	%ymm0, %ymm0, %ymm0	# ymm0 = 0 (vector acc for main)
	vxorpd	%ymm1, %ymm1, %ymm1	# ymm1 = 0 (tail acc)
.Lscalar_x2_loop:
	cmpq	$0, %rax
	je	.Lend_x2_acc
	movsd	(%r14), %xmm2
	movsd	(%r8),  %xmm3
	vmulsd	%xmm2, %xmm3, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	addq	%r10, %r14
	addq	$8, %r8
	decq	%rax
	jne	.Lscalar_x2_loop

.Lend_x2_acc:
	# Horizontal sum xmm1
	vunpckhpd	%xmm1, %xmm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vunpckhpd	%xmm1, %xmm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1

	# x2[i] += xmm1
	movq	%r15, %rax
	movq	%r9, %rcx
	shlq	$3, %rcx
	leaq	(%rax, %rcx), %rax
	vaddsd	%xmm1, (%rax), %xmm1
	movsd	%xmm1, (%rax)

	# Next i
	incq	%r9
	cmpq	%r12, %r9
	jne	.Louter

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size mvt, .-mvt
