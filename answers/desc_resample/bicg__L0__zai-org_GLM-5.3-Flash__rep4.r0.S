# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# computes:
#   for (i = 0; i < m; i++) s[i] = 0.0;
#   for (i = 0; i < n; i++) {
#       q[i] = 0.0;
#       for (j = 0; j < m; j++) {
#           s[j] += r[i] * A[i*m + j];
#           q[i] += A[i*m + j] * p[j];
#       }
#   }
#
# System V AMD64 calling convention:
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r

	.text
	.globl bicg
	.type  bicg, @function
bicg:
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	movq %rdi, %rbx          # rbx = m
	movq %r9,  %r15          # r15 = p (base)
	movq %rdx, %r12          # r12 = A (row pointer, starts at A[0][0])
	movq %r8,  %r13          # r13 = q (walker)
	movq %rcx, %rdx          # rdx = s (base)
	movq 48(%rsp), %r14      # r14 = r (7th argument, walker)

	# ---------------- zero s[0..m-1] ----------------
	movq %rdx, %rcx          # rcx = s walker
	movq %rbx, %r10          # r10 = m (counter)
.Lzero:
	movq $0, (%rcx)
	addq $8, %rcx
	decq %r10
	jne .Lzero

	# ---------------- outer loop over i (rows of A) ----------------
.Louter:
	movsd (%r14), %xmm3      # xmm3 = r[i]
	pxor   %xmm0, %xmm0      # xmm0 = q[i] accumulator (0.0)

	movq %rdx, %rcx          # rcx = s walker (reset to s base each row)
	movq %r12, %rax          # rax = A walker (reset to row start)
	movq %r15, %rdi          # rdi = p walker (reset to p base)
	movq %rbx, %r10          # r10 = j counter = m

	# ---------------- inner loop over j (columns of A) ----------------
.Linner:
	movsd (%rax), %xmm4      # xmm4 = A[i*m + j]
	movapd %xmm4, %xmm5      # xmm5 = A[i*m + j]
	mulsd  %xmm3, %xmm5      # xmm5 = r[i] * A[i*m + j]
	addsd  (%rcx), %xmm5     # xmm5 = s[j] + r[i]*A[i*m + j]
	movsd  %xmm5, (%rcx)     # s[j] = xmm5
	mulsd  (%rdi), %xmm4     # xmm4 = A[i*m + j] * p[j]
	addsd  %xmm4, %xmm0      # q sum += ...
	addq  $8, %rax
	addq  $8, %rcx
	addq  $8, %rdi
	decq  %r10
	jne .Linner

	movsd %xmm0, (%r13)      # q[i] = accumulated sum
	addq  $8, %r13           # advance q
	leaq  (%r12,%rbx,8), %r12  # advance A row pointer by m doubles
	addq  $8, %r14           # advance r
	decq  %rsi               # i++
	jne .Louter

.Ldone:
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret
	.size bicg, .-bicg
