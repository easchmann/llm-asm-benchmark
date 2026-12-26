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
# Uses AVX/AVX2 (FMA, vbroadcastsd mem-form).  No AVX-512, no calls.

	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	# stack args: 0(%rsp)=ret addr, r (7th arg) at 40(%rsp) after 4 pushes

	# ---- register assignments -------------------------------------------
	# rdi = m                      (constant)
	# rsi = rows remaining (n)
	# rdx = current row of A (advances by m*8 each row)
	# r10 = s base
	# r11 = p base
	# rbx = current q element pointer (advances 8 bytes per row)
	# r12 = current r element pointer (advances 8 bytes per row)
	# r14 = m*8  (row byte stride)
	# ymm15 = 0.0  (for zeroing s)
	# ymm0 = q[i] accumulator, ymm1 = r[i] broadcast, ymm2/ymm3 scratch
	# rcx  = inner-loop byte offset j*8, rax = m*8, r13 = vector limit

	movq	%r8,  %rbx		# q
	movq	%r9,  %r11		# p
	movq	%rcx, %r10		# s
	movq	40(%rsp), %r12		# r  (first stack argument)
	movq	%rdi, %r14
	shlq	$3, %r14		# r14 = m*8

	vxorps	%ymm15, %ymm15, %ymm15	# zero vector

	# ---- zero s[0..m-1] --------------------------------------------------
	movq	%r14, %rax		# total bytes = m*8
	xorl	%ecx, %ecx
.Lzero_vec:
	leaq	32(%rcx), %r13
	cmpq	%rax, %r13
	ja	.Lzero_tail
	vmovupd	%ymm15, (%r10,%rcx)	# s[j..j+3] = 0
	movq	%r13, %rcx
	jmp	.Lzero_vec
.Lzero_tail:
	cmpq	%rax, %rcx
	jae	.Lzero_done
	vmovsd	%xmm15, (%r10,%rcx)	# s[j] = 0
	addq	$8, %rcx
	jmp	.Lzero_tail
.Lzero_done:

	# ---- main loop over rows i = 0 .. n-1 --------------------------------
.Lrow:
	vxorps	%ymm0, %ymm0, %ymm0	# q[i] accumulator = 0
	vbroadcastsd	(%r12), %ymm1	# ymm1 = r[i] in all lanes

	movq	%r14, %rax		# m*8 total bytes
	movq	%rax, %r13
	andq	$-32, %r13		# r13 = floor(m*8/32)*32, vector limit

	xorl	%ecx, %ecx		# j (bytes) = 0

.Lj_vec:
	cmpq	%r13, %rcx
	jae	.Lj_tail
	vmovupd	(%rdx,%rcx), %ymm2	# ymm2 = A[i*m+j .. +3]
	vmovupd	(%r10,%rcx), %ymm3	# ymm3 = s[j .. +3]
	vfmadd231pd %ymm2, %ymm1, %ymm3	# ymm3 += r[i] * A[...]
	vmovupd	%ymm3, (%r10,%rcx)	# store back s[j .. +3]
	vfmadd231pd (%r11,%rcx), %ymm2, %ymm0 # acc += A[...] * p[j .. +3]
	addq	$32, %rcx
	jmp	.Lj_vec

.Lj_tail:
	cmpq	%rax, %rcx
	jae	.Lj_end
	vmovsd	(%rdx,%rcx), %xmm2	# xmm2 = A[i*m+j]
	vmovsd	(%r10,%rcx), %xmm3	# xmm3 = s[j]
	vfmadd231sd %xmm2, %xmm1, %xmm3	# xmm3 += r[i] * A[..]
	vmovsd	%xmm3, (%r10,%rcx)
	vfmadd231sd (%r11,%rcx), %xmm2, %xmm0 # acc += A[..] * p[j]
	addq	$8, %rcx
	jmp	.Lj_tail

.Lj_end:
	# horizontal sum of the 4 accumulator lanes -> q[i]
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	# [l0+l2, l1+l3]
	vhaddpd	%xmm0, %xmm0, %xmm0	# total in low lane
	vmovsd	%xmm0, (%rbx)		# q[i] = sum

	addq	$8, %rbx		# next q[i]
	addq	%r14, %rdx		# next row of A
	addq	$8, %r12		# next r[i]
	decq	%rsi
	jnz	.Lrow

	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	bicg, .-bicg
