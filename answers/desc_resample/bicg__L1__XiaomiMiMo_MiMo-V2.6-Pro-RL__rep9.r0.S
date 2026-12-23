	.file	"bicg.S"
	.text
	.p2align 4
	.globl	bicg
	.type	bicg,@function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r);
#
#   A is n x m, row-major:  A[i][j] == A[i*m + j]
#   s,p : m elements        q,r : n elements
#
# System V AMD64 arguments:
#   rdi = m,  rsi = n,  rdx = A,  rcx = s,  r8 = q,  r9 = p,  8(%rsp) = r
#
# Strategy: for every row i
#     q[i] = sum_j A[i][j]*p[j]           (vector accumulators + tail sum)
#     s[j] += r[i]*A[i][j]                 (fused into the same pass over A)
# so A is read only once per row.  Whole array s is zeroed first.

bicg:
	movq	8(%rsp), %r10		# r (7th argument) -- read before using the stack
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r15

	movq	%rdi, %r12		# r12 = m
	movq	%rdi, %r13
	shlq	$3, %r13		# r13 = m*8 = row stride (bytes)
	movq	%rsi, %r11		# r11 = n
	movq	%rcx, %rbx		# rbx = s base
	movq	%r9,  %r15		# r15 = p base

	# ------------------------------------------------------------
	# s[0 .. m-1] = 0
	# ------------------------------------------------------------
	movq	%rbx, %rdi		# s cursor
	movq	%r12, %rsi		# remaining elements
	vxorpd	%ymm0, %ymm0, %ymm0	# ymm0 = zero (4 doubles)
	cmpq	$4, %rsi
	jb	.Lz_scalar
	.p2align 4
.Lz_vec:
	vmovupd	%ymm0, (%rdi)
	addq	$32, %rdi
	subq	$4, %rsi
	cmpq	$4, %rsi
	jae	.Lz_vec
.Lz_scalar:
	testq	%rsi, %rsi
	jz	.Lz_done
.Lz_1:
	vmovsd	%xmm0, (%rdi)		# 8-byte zero store
	addq	$8, %rdi
	decq	%rsi
	jnz	.Lz_1
.Lz_done:

	# ------------------------------------------------------------
	# row loop:  rcx = s cursor, r9 = p cursor, rdx = A cursor,
	#            r8 = q cursor, r10 = r cursor
	# ------------------------------------------------------------
	movq	%rbx,  %rcx
	movq	%r15,  %r9

.Lrow:
	vmovsd	(%r10), %xmm15		# xmm15 = r[i]
	vbroadcastsd %xmm15, %ymm5	# ymm5  = c = r[i] in every lane

	vxorpd	%ymm0, %ymm0, %ymm0	# acc0 for q[i]
	vxorpd	%ymm1, %ymm1, %ymm1	# acc1 for q[i]
	vxorpd	%xmm12, %xmm12, %xmm12	# scalar partial sum for q[i]

	movq	%r12, %rsi
	shrq	$3, %rsi		# number of 8-element blocks
	movq	%r12, %rdi
	andq	$7, %rdi		# leftover elements
	testq	%rsi, %rsi
	jz	.Ltail4

	.p2align 4
.Lblk8:
	vmovupd	(%rdx),     %ymm2	# A[j .. j+3]
	vmovupd	32(%rdx),   %ymm3	# A[j+4 .. j+7]
	vmovupd	(%r9),      %ymm4	# p[j .. j+3]
	vmovupd	32(%r9),    %ymm6	# p[j+4 .. j+7]
	vmulpd	%ymm4, %ymm2, %ymm8	# A*p
	vmulpd	%ymm6, %ymm3, %ymm9
	vmovupd	(%rcx),     %ymm10	# s[j .. j+3]
	vmovupd	32(%rcx),   %ymm11	# s[j+4 .. j+7]
	vaddpd	%ymm8, %ymm0, %ymm0	# q accumulation
	vaddpd	%ymm9, %ymm1, %ymm1
	vmulpd	%ymm5, %ymm2, %ymm2	# c * A
	vmulpd	%ymm5, %ymm3, %ymm3
	vaddpd	%ymm2, %ymm10, %ymm10	# s += c*A
	vaddpd	%ymm3, %ymm11, %ymm11
	vmovupd	%ymm10, (%rcx)
	vmovupd	%ymm11, 32(%rcx)
	addq	$64, %rdx
	addq	$64, %r9
	addq	$64, %rcx
	decq	%rsi
	jnz	.Lblk8

	# --- remainder: 4 elements (still < 8 left) ---
.Ltail4:
	cmpq	$4, %rdi
	jb	.Ltail1
	vmovupd	(%rdx), %ymm2
	vmovupd	(%r9),  %ymm4
	vmulpd	%ymm4, %ymm2, %ymm8
	vaddpd	%ymm8, %ymm0, %ymm0
	vmulpd	%ymm5, %ymm2, %ymm2
	vaddpd	%ymm2, (%rcx), %ymm2
	vmovupd	%ymm2, (%rcx)
	addq	$32, %rdx
	addq	$32, %r9
	addq	$32, %rcx
	subq	$4, %rdi

	# --- remainder: 1..3 scalar elements ---
.Ltail1:
	testq	%rdi, %rdi
	jz	.Lreduce
.L1:
	vmovsd	(%rdx), %xmm2		# a = A[i][j]
	vmovsd	(%r9),  %xmm4		# p[j]
	vmulsd	%xmm4, %xmm2, %xmm8	# a*p
	vaddsd	%xmm8, %xmm12, %xmm12	# tail sum for q[i]
	vmulsd	%xmm5, %xmm2, %xmm2	# c*a
	vaddsd	%xmm2, (%rcx), %xmm2	# s[j] + c*a
	vmovsd	%xmm2, (%rcx)
	addq	$8, %rdx
	addq	$8, %r9
	addq	$8, %rcx
	decq	%rdi
	jnz	.L1

	# --- horizontal reduction -> q[i] ---
.Lreduce:
	vaddpd	%ymm1, %ymm0, %ymm0	# lane-wise: acc0 + acc1
	vextractf128 $1, %ymm0, %xmm1	# high 128 bits
	vaddpd	%xmm1, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0	# full 4-lane sum in xmm0[0]
	vaddsd	%xmm12, %xmm0, %xmm0	# add scalar tail
	vmovsd	%xmm0, (%r8)		# q[i]

	# --- next row ---
	addq	%r13, %rdx		# A += m (rows of m doubles)
	addq	$8, %r8			# &q[i+1]
	addq	$8, %r10		# &r[i+1]
	movq	%rbx, %rcx		# s cursor = s base
	movq	%r15, %r9		# p cursor = p base
	decq	%r11
	jnz	.Lrow

	vzeroupper
	popq	%r15
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	bicg,.-bicg
	.section	.note.GNU-stack,"",@progbits
