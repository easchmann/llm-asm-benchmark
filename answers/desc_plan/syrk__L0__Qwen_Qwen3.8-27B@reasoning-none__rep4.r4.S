	.text
	.globl syrk
	.type syrk, @function
	.align 16

syrk:
	# Prologue
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r11

	# Save input arguments
	movq	%rdi, %r12      # r12 = n
	movq	%rsi, %r14      # r14 = m
	movapd	%xmm0, %xmm2   # xmm2 = alpha
	movapd	%xmm1, %xmm3   # xmm3 = beta
	movq	%rdx, %r15      # r15 = C pointer
	movq	%rcx, %r13      # r13 = A pointer

	# Create beta vector (beta replicated to all 4 lanes)
	movhlps	%xmm3, %xmm3

	# Outer loop: i = 0 to n-1
	movq	$0, %r8
	cmpq	%r12, %r8
	je	.Lepilogue

.Louter_loop:
	# r8 = i, r12 = n, r14 = m, r15 = C, r13 = A

	# Compute C[i] base: C + i * n * 8
	movq	%r8, %rax
	imulq	%r12, %rax
	leaq	(,%rax,8), %rax
	addq	%r15, %rax       # rax = &C[i][0]
	movq	%rax, %rbx        # rbx = &C[i][0]

	# Scale C[i][0..i] by beta: (i+1) elements
	movq	%r8, %rax
	addq	$1, %rax
	movq	%rax, %r10        # r10 = count = i+1
	movq	%rax, %rcx        # rcx = i+1 for tail calculation
	shrq	$2, %r10         # r10 = (i+1) / 4 full blocks

	cmpq	$0, %r10
	jle	.Lscale_tail

.Lscale_vec:
	movapd	0(,%rbx), %xmm5
	mulpd	%xmm3, %xmm5
	movapd	%xmm5, 0(,%rbx)
	addq	$32, %rbx
	decq	%r10
	jg	.Lscale_vec

.Lscale_tail:
	movq	%rcx, %rax
	andq	$3, %rax           # rax = (i+1) % 4
	cmpq	$0, %rax
	je	.Ldone_scale
	cmpq	$1, %rax
	jb	.Lscale_t1
	cmpq	$2, %rax
	jb	.Lscale_t2
	cmpq	$3, %rax
	jb	.Lscale_t3
.Lscale_t4:
	movsd	0(,%rbx), %xmm5
	mulpd	%xmm3, %xmm5
	movsd	%xmm5, 0(,%rbx)
	addq	$8, %rbx
.Lscale_t3:
	movsd	0(,%rbx), %xmm5
	mulpd	%xmm3, %xmm5
	movsd	%xmm5, 0(,%rbx)
	addq	$8, %rbx
.Lscale_t2:
	movsd	0(,%rbx), %xmm5
	mulpd	%xmm3, %xmm5
	movsd	%xmm5, 0(,%rbx)
	addq	$8, %rbx
.Lscale_t1:
	movsd	0(,%rbx), %xmm5
	mulpd	%xmm3, %xmm5
	movsd	%xmm5, 0(,%rbx)

.Ldone_scale:
	# For j = 0 to i: C[i][j] += alpha * dot(A[i], A[j])
	# Reset rbx to &C[i][0]
	movq	%r8, %rax
	imulq	%r12, %rax
	leaq	(,%rax,8), %rax
	addq	%r15, %rax
	movq	%rax, %rbx        # rbx = &C[i][0]

	# A[i] pointer: A + i * m
	movq	%r8, %rax
	imulq	%r14, %rax
	leaq	(,%rax,8), %rax
	addq	%r13, %rax
	movq	%rax, %r11        # r11 = &A[i][0]

	# j loop: j = 0 to i
	movq	$0, %r9
	cmpq	%r8, %r9
	jg	.Lnext_i

.Lj_loop:
	# A[j] pointer: A + j * m
	movq	%r9, %rax
	imulq	%r14, %rax
	leaq	(,%rax,8), %rax
	addq	%r13, %rax
	movq	%rax, %r10        # r10 = &A[j][0]

	# Compute dot = A[i][0..m-1] . A[j][0..m-1]
	# Use xmm4 as dot accumulator vector
	pxor	%xmm4, %xmm4

	# r11 = &A[i][0], r10 = &A[j][0]
	# Process m elements in blocks of 4
	movq	%r14, %rax        # rax = m
	shrq	$2, %rax          # rax = m / 4

	movq	%r11, %rcx        # rcx = ptr to A[i][k]
	movq	%r10, %rdx        # rdx = ptr to A[j][k]

	cmpq	$0, %rax
	jle	.Ldot_tail

.Ldot_vec:
	movapd	0(,%rcx), %xmm0
	movapd	0(,%rdx), %xmm1
	mulpd	%xmm1, %xmm0
	addpd	%xmm0, %xmm4
	addq	$32, %rcx
	addq	$32, %rdx
	decq	%rax
	jg	.Ldot_vec

.Ldot_tail:
	movq	%r14, %rax
	andq	$3, %rax           # rax = m % 4
	cmpq	$0, %rax
	je	.Ldot_done
	cmpq	$1, %rax
	jb	.Ldot_t1
	cmpq	$2, %rax
	jb	.Ldot_t2
	cmpq	$3, %rax
	jb	.Ldot_t3
.Ldot_t4:
	movsd	0(,%rcx), %xmm0
	movsd	0(,%rdx), %xmm1
	mulpd	%xmm1, %xmm0
	movapd	%xmm4, %xmm5
	movsd	%xmm0, %xmm6
	addsd	%xmm6, %xmm5
	movapd	%xmm5, %xmm4
	addq	$8, %rcx
	addq	$8, %rdx
.Ldot_t3:
	movsd	0(,%rcx), %xmm0
	movsd	0(,%rdx), %xmm1
	mulpd	%xmm1, %xmm0
	movapd	%xmm4, %xmm5
	movsd	%xmm0, %xmm6
	shufpd	$0x1, %xmm6, %xmm6
	addsd	%xmm6, %xmm5
	movapd	%xmm5, %xmm4
	addq	$8, %rcx
	addq	$8, %rdx
.Ldot_t2:
	movsd	0(,%rcx), %xmm0
	movsd	0(,%rdx), %xmm1
	mulpd	%xmm1, %xmm0
	movapd	%xmm4, %xmm5
	movsd	%xmm0, %xmm6
	shufpd	$0x1, %xmm6, %xmm6
	movhlps	%xmm6, %xmm6
	addsd	%xmm6, %xmm5
	movapd	%xmm5, %xmm4
	addq	$8, %rcx
	addq	$8, %rdx
.Ldot_t1:
	movsd	0(,%rcx), %xmm0
	movsd	0(,%rdx), %xmm1
	mulpd	%xmm1, %xmm0
	movapd	%xmm4, %xmm5
	movsd	%xmm0, %xmm6
	shufpd	$0x1, %xmm6, %xmm6
	movhlps	%xmm6, %xmm6
	movhlps	%xmm6, %xmm6
	addsd	%xmm6, %xmm5
	movapd	%xmm5, %xmm4

.Ldot_done:
	# Horizontal sum of xmm4 to get scalar dot
	# Sum all 4 lanes: use addpd shuffles
	movapd	%xmm4, %xmm5
	shufpd	$1, %xmm5, %xmm5   # swap lanes: (a1, a0, a3, a2)
	addpd	%xmm5, %xmm4        # (a0+a1, a1+a0, a2+a3, a3+a2)
	movapd	%xmm4, %xmm5
	shufpd	$1, %xmm5, %xmm5   # swap again
	addpd	%xmm5, %xmm4        # (sum, sum, sum, sum)

	# Extract low double as scalar dot
	movsd	%xmm4, %xmm0         # xmm0 low = dot

	# C[i][j] += alpha * dot
	movsd	(%rbx), %xmm1          # load C[i][j]
	mulpd	%xmm2, %xmm0         # xmm0 = alpha * dot
	addsd	%xmm0, %xmm1         # xmm1 = C + alpha*dot
	movsd	%xmm1, (%rbx)          # store back

	# Advance rbx to next C[i][j+1]
	addq	$8, %rbx

	# Next j
	incq	%r9
	cmpq	%r8, %r9
	jle	.Lj_loop

.Lnext_i:
	incq	%r8
	cmpq	%r12, %r8
	jl	.Louter_loop

.Lepilogue:
	popq	%r11
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size syrk, .-syrk
