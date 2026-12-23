# call-id: 951294
#
# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp);
#
#   tmp = A * x        (m doubles)
#   y   = A^T * tmp    (n doubles)
#
# A is m x n, row-major: A[i*n + j]. x,y: n doubles. tmp: m doubles.
# GNU assembler, AT&T syntax, x86-64 System V.
# Uses only AVX (256-bit FP) and SSE2-style scalar moves.
# No AVX-512, no FMA3, no calls, no alignment or size assumptions.
#
# Every loop is "compare first", so loop bounds are handled uniformly:
# the 4-wide vector loop covers j in [0, n&~3), the scalar tail covers
# the remaining j in [n&~3, n). Each element is processed exactly once.

	.text
	.globl atax
	.type atax, @function
	.align 16

atax:
	.byte 0xF3, 0x0F, 0x1E, 0xFA	# endbr64
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14

	# SysV args: rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
	movq %rdi, %rbp			# rbp = m
	movq %rdx, %r12			# r12 = A base pointer
	movq %r9,  %r14			# r14 = tmp base pointer
	movq %rsi, %r10
	shlq $3, %r10			# r10 = 8*n (row stride in bytes; rsi = n stays intact)
	movq %rsi, %r11
	andq $-4, %r11			# r11 = n & ~3  (end of 4-wide vector part)

	# ------------------------------------------------------------------
	# Phase 1: for each row i:  tmp[i] = sum_j A[i][j] * x[j]
	# ------------------------------------------------------------------
	testq %rbp, %rbp
	jz .Lp1_done
	movq %rbp, %r13			# r13 = rows left
.Lp1_row:
	vxorps %xmm0, %xmm0, %xmm0	# ymm0 = vector accumulator (4 lanes)
	vxorps %xmm2, %xmm2, %xmm2	# xmm2 = scalar accumulator for tail
	xorl %eax, %eax			# rax = column index j

.Lp1_vec:
	cmpq %r11, %rax			# while (j < (n & ~3))
	jae .Lp1_tail
	vmovupd (%rdx,%rax,8), %ymm1	# A[i][j .. j+3]
	vmulpd (%rcx,%rax,8), %ymm1, %ymm1   # * x[j .. j+3]
	vaddpd %ymm1, %ymm0, %ymm0
	addq $4, %rax
	jmp .Lp1_vec

.Lp1_tail:
	cmpq %rsi, %rax			# while (j < n)
	jae .Lp1_red
	vmovsd (%rdx,%rax,8), %xmm1	# A[i][j]
	vmulsd (%rcx,%rax,8), %xmm1, %xmm1
	vaddsd %xmm1, %xmm2, %xmm2
	incq %rax
	jmp .Lp1_tail

.Lp1_red:				# horizontal sum of ymm0, plus tail
	vextractf128 $1, %ymm0, %xmm1	# xmm1 = [p2, p3]
	vaddpd %xmm1, %xmm0, %xmm0	# xmm0 = [p0+p2, p1+p3]
	vunpckhpd %xmm0, %xmm0, %xmm1	# xmm1 = { hi, hi } = [p1+p3, p1+p3]
	vaddsd %xmm1, %xmm0, %xmm0	# p0+p1+p2+p3
	vaddsd %xmm2, %xmm0, %xmm0	# + scalar tail sum
	vmovsd %xmm0, (%r9)		# tmp[i] = total
	addq $8, %r9			# next tmp slot
	addq %r10, %rdx			# next row of A (advance 8*n bytes)
	decq %r13
	jnz .Lp1_row
.Lp1_done:

	# ------------------------------------------------------------------
	# Zero y[0 .. n-1] (y is output-only; old contents are undefined)
	# ------------------------------------------------------------------
	xorl %eax, %eax
	vxorps %ymm1, %ymm1, %ymm1
.Lz_vec:
	cmpq %r11, %rax
	jae .Lz_tail
	vmovupd %ymm1, (%r8,%rax,8)
	addq $4, %rax
	jmp .Lz_vec
.Lz_tail:
	cmpq %rsi, %rax
	jae .Lz_done
	vmovsd %xmm1, (%r8,%rax,8)
	incq %rax
	jmp .Lz_tail
.Lz_done:

	# ------------------------------------------------------------------
	# Phase 2: for each row i:  y[j] += tmp[i] * A[i][j],  j = 0..n-1
	# ------------------------------------------------------------------
	movq %r12, %rdx			# A cursor back to base
	movq %r14, %r9			# tmp cursor back to base
	testq %rbp, %rbp
	jz .Lp2_done
	movq %rbp, %r13			# r13 = rows left
.Lp2_row:
	vbroadcastsd (%r9), %ymm0	# all lanes = tmp[i]
	addq $8, %r9			# next tmp slot
	xorl %eax, %eax			# j = 0

.Lp2_vec:
	cmpq %r11, %rax
	jae .Lp2_tail
	vmovupd (%rdx,%rax,8), %ymm1	# A[i][j .. j+3]
	vmulpd %ymm0, %ymm1, %ymm1	# * tmp[i]
	vaddpd (%r8,%rax,8), %ymm1, %ymm1   # + y[j .. j+3]
	vmovupd %ymm1, (%r8,%rax,8)
	addq $4, %rax
	jmp .Lp2_vec

.Lp2_tail:
	cmpq %rsi, %rax
	jae .Lp2_next
	vmovsd (%rdx,%rax,8), %xmm1	# A[i][j]
	vmulsd %xmm0, %xmm1, %xmm1	# * tmp[i]
	vaddsd (%r8,%rax,8), %xmm1, %xmm1   # + y[j]
	vmovsd %xmm1, (%r8,%rax,8)
	incq %rax
	jmp .Lp2_tail

.Lp2_next:
	addq %r10, %rdx			# next row of A
	decq %r13
	jnz .Lp2_row
.Lp2_done:

	vzeroupper
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	ret

	.size atax, .-atax

	.section .note.GNU-stack,"",@progbits
