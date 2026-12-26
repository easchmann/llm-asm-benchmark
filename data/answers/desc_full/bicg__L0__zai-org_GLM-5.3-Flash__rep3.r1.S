# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# for (long i = 0; i < m; i++) s[i] = 0.0;
# for (long i = 0; i < n; i++) {
#     q[i] = 0.0;
#     for (long j = 0; j < m; j++) {
#         s[j] += r[i] * A[i*m + j];
#         q[i] += A[i*m + j] * p[j];
#     }
# }
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses AVX/AVX2 (FMA3).  No AVX-512, no external calls.

	.text
	.globl	bicg
	.type	bicg, @function

# Register assignments:
#   rdi = m (constant, later unused)
#   rsi = rows remaining (n)
#   rdx = current row of A (advanced by m*8 each row)
#   r13 = s base
#   r14 = p base
#   r15 = m*8 (row byte stride / inner-loop total bytes)
#   rbx = current q element pointer (advances 8 bytes per row)
#   r12 = current r element pointer (advances 8 bytes per row)
#   rax = vector byte limit, rcx = inner-loop byte offset
#   ymm15 = 0.0, ymm0 = q accumulator, ymm1 = r[i] broadcast, ymm2..4 scratch

bicg:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	# stack layout now: 0(%rsp)=ret addr, 8(%rsp)=old rbx, ..., 48(%rsp)=r (7th arg)

	movq	%rdi, %r15
	shlq	$3, %r15		# r15 = m*8
	movq	%rcx, %r13		# s   (4th arg)
	movq	%r9,  %r14		# p   (6th arg)
	movq	%r8,  %rbx		# q   (5th arg)
	movq	48(%rsp), %r12		# r   (7th arg, on stack)

	vxorps	%ymm15, %ymm15, %ymm15	# zero vector

	# ---- zero s[0..m-1] --------------------------------------------------
	movq	%r15, %rax
	andq	$-32, %rax		# rax = bytes covered by 32-byte chunks
	xorl	%ecx, %ecx
.Lzero_vec:
	cmpq	%rax, %rcx
	jae	.Lzero_tail
	vmovupd	%ymm15, (%r13,%rcx)	# s[j..j+3] = 0
	addq	$32, %rcx
	jmp	.Lzero_vec
.Lzero_tail:
	cmpq	%r15, %rcx
	jae	.Lzero_done
	vmovsd	%xmm15, (%r13,%rcx)	# s[j] = 0
	addq	$8, %rcx
	jmp	.Lzero_tail
.Lzero_done:

	# ---- main loop over rows i = 0 .. n-1 --------------------------------
.Lrow:
	vxorps	%ymm0, %ymm0, %ymm0	# q[i] accumulator = 0
	vbroadcastsd (%r12), %ymm1	# ymm1 = r[i] in all lanes

	movq	%r15, %rax
	andq	$-32, %rax		# rax = vector byte limit
	xorl	%ecx, %ecx		# j (in bytes) = 0

.Lj_vec:
	cmpq	%rax, %rcx
	jae	.Lj_tail
	vmovupd	(%rdx,%rcx), %ymm2	# ymm2 = A[i*m+j .. j+3]
	vmovupd	(%r13,%rcx), %ymm3	# ymm3 = s[j .. j+3]
	vmovupd	(%r14,%rcx), %ymm4	# ymm4 = p[j .. j+3]
	vfmadd231pd %ymm2, %ymm1, %ymm3	# ymm3 += A * r[i]
	vmovupd	%ymm3, (%r13,%rcx)	# store s[j .. j+3]
	vfmadd231pd %ymm4, %ymm2, %ymm0	# acc += p * A
	addq	$32, %rcx
	jmp	.Lj_vec

.Lj_tail:
	cmpq	%r15, %rcx
	jae	.Lj_end
	vmovsd	(%rdx,%rcx), %xmm2	# xmm2 = A[i*m+j]
	vmovsd	(%r13,%rcx), %xmm3	# xmm3 = s[j]
	vmovsd	(%r14,%rcx), %xmm4	# xmm4 = p[j]
	vfmadd231sd %xmm2, %xmm1, %xmm3	# xmm3 += A * r[i]
	vmovsd	%xmm3, (%r13,%rcx)	# store s[j]
	vfmadd231sd %xmm4, %xmm2, %xmm0	# acc += p * A
	addq	$8, %rcx
	jmp	.Lj_tail

.Lj_end:
	# horizontal sum of the 4 accumulator lanes -> q[i]
	vextractf128 $1, %ymm0, %xmm2	# xmm2 = [l2, l3]
	vaddpd	%xmm2, %xmm0, %xmm0	# xmm0 = [l0+l2, l1+l3]
	vunpckhpd %xmm0, %xmm0, %xmm2	# xmm2 = [l1+l3, l1+l3]
	vaddsd	%xmm2, %xmm0, %xmm0	# low = (l0+l2) + (l1+l3)
	vmovsd	%xmm0, (%rbx)		# q[i] = total

	addq	$8, %rbx		# next q[i]
	addq	%r15, %rdx		# next row of A
	addq	$8, %r12		# next r[i]
	decq	%rsi
	jnz	.Lrow

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	bicg, .-bicg
