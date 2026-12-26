# call-id: 082715
#
# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp);
#
# Computes   y = A^T * (A * x)
#   A  : m x n double matrix, row-major, element (i,j) at A[ i*n + j ]
#   x  : n doubles (input)
#   y  : n doubles (output)
#   tmp: m doubles (scratch)
#
# Strategy:
#   Phase 1: tmp[i]  = sum_j A[i*n+j] * x[j]        (row-major dot products)
#   Phase 2: y = 0 ; y[j] += tmp[i] * A[i*n+j]      (streamed row updates)
# Both phases are vectorized 4-wide with AVX (256-bit) plus scalar tails,
# so no alignment or size assumptions are made.

	.text
	.globl atax
	.type atax, @function
	.align 16

atax:
	.byte 0xF3, 0x0F, 0x1E, 0xFA	# endbr64 (plain NOP when CET is unused)
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# SysV args: rdi = m   rsi = n   rdx = A   rcx = x   r8 = y   r9 = tmp
	movq %rdx, %r12			# r12 = A base pointer
	movq %rdi, %rbp			# rbp = m
	movq %r9,  %r14			# r14 = tmp base pointer
	movq %rsi, %r10
	shlq $3, %r10			# r10 = n*8 (row stride in bytes)
	movq %rsi, %r11
	andq $-4, %r11			# r11 = n & ~3  (vector-chunk bound)
	movq %rsi, %r15
	andq $-8, %r15			# r15 = n & ~7  (unrolled-chunk bound)

	# ------------------------------------------------------------------
	# Phase 1: tmp[i] = sum_j A[i*n+j] * x[j]
	# ------------------------------------------------------------------
	movq %rbp, %r13			# r13 = row counter
	testq %r13, %r13
	jz .Lp1_rows_done

.Lp1_row:
	vxorps %xmm0, %xmm0, %xmm0	# acc0 = 0.0 (clears all of ymm0)
	vxorps %xmm5, %xmm5, %xmm5	# acc1 = 0.0 (second accumulator)
	xorl %eax, %eax			# rax = element index j

	testq %r15, %r15
	jz .Lp1_vec4
.Lp1_vec8:				# 8 elements / iteration
	vmovupd (%rdx,%rax,8), %ymm1
	vmulpd (%rcx,%rax,8), %ymm1, %ymm1
	vaddpd %ymm1, %ymm0, %ymm0
	vmovupd 32(%rdx,%rax,8), %ymm1
	vmulpd 32(%rcx,%rax,8), %ymm1, %ymm1
	vaddpd %ymm1, %ymm5, %ymm5
	addq $8, %rax
	cmpq %r15, %rax
	jb .Lp1_vec8

.Lp1_vec4:				# remaining 4-element chunks
	cmpq %r11, %rax
	jae .Lp1_tail
.Lp1_vec4_loop:
	vmovupd (%rdx,%rax,8), %ymm1
	vmulpd (%rcx,%rax,8), %ymm1, %ymm1
	vaddpd %ymm1, %ymm0, %ymm0
	addq $4, %rax
	cmpq %r11, %rax
	jb .Lp1_vec4_loop

.Lp1_tail:				# scalar remainder (0..3 elements)
	cmpq %rsi, %rax
	jae .Lp1_hsum
.Lp1_tail_loop:
	vmovsd (%rdx,%rax,8), %xmm1
	vmulsd (%rcx,%rax,8), %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0
	incq %rax
	cmpq %rsi, %rax
	jb .Lp1_tail_loop

.Lp1_hsum:				# horizontal sum of acc0 + acc1
	vaddpd %ymm5, %ymm0, %ymm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd %xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0
	vmovsd %xmm0, (%r9)		# tmp[i] = result
	addq $8, %r9
	addq %r10, %rdx			# advance to next row of A
	decq %r13
	jnz .Lp1_row
.Lp1_rows_done:

	# ------------------------------------------------------------------
	# Phase 2: y = 0 ; for i in 0..m-1: y[j] += tmp[i] * A[i*n+j]
	# ------------------------------------------------------------------
	vxorps %xmm1, %xmm1, %xmm1	# zero (all of ymm1)
	xorl %eax, %eax

	testq %r11, %r11
	jz .Lzero_tail
.Lzero_vec:
	vmovupd %ymm1, (%r8,%rax,8)
	addq $4, %rax
	cmpq %r11, %rax
	jb .Lzero_vec
.Lzero_tail:
	cmpq %rsi, %rax
	jae .Lzero_done
	vmovsd %xmm1, (%r8,%rax,8)
	incq %rax
	jmp .Lzero_tail
.Lzero_done:

	movq %r12, %rdx			# A base pointer again
	movq %r14, %r9			# tmp base pointer again
	movq %rbp, %r13			# row counter
	testq %r13, %r13
	jz .Lp2_rows_done

.Lp2_row:
	vbroadcastsd (%r9), %ymm0	# all lanes = tmp[i]
	addq $8, %r9
	xorl %eax, %eax

	testq %r15, %r15
	jz .Lp2_vec4
.Lp2_vec8:				# 8 columns / iteration
	vmovupd (%rdx,%rax,8), %ymm1
	vmulpd %ymm0, %ymm1, %ymm1
	vaddpd (%r8,%rax,8), %ymm1, %ymm2
	vmovupd %ymm2, (%r8,%rax,8)
	vmovupd 32(%rdx,%rax,8), %ymm1
	vmulpd %ymm0, %ymm1, %ymm1
	vaddpd 32(%r8,%rax,8), %ymm1, %ymm2
	vmovupd %ymm2, 32(%r8,%rax,8)
	addq $8, %rax
	cmpq %r15, %rax
	jb .Lp2_vec8

.Lp2_vec4:
	cmpq %r11, %rax
	jae .Lp2_tail
.Lp2_vec4_loop:
	vmovupd (%rdx,%rax,8), %ymm1
	vmulpd %ymm0, %ymm1, %ymm1
	vaddpd (%r8,%rax,8), %ymm1, %ymm2
	vmovupd %ymm2, (%r8,%rax,8)
	addq $4, %rax
	cmpq %r11, %rax
	jb .Lp2_vec4_loop

.Lp2_tail:				# scalar remainder (0..3 elements)
	cmpq %rsi, %rax
	jae .Lp2_next
.Lp2_tail_loop:
	vmovsd (%rdx,%rax,8), %xmm1
	vmulsd %xmm0, %xmm1, %xmm1
	vaddsd (%r8,%rax,8), %xmm1, %xmm2
	vmovsd %xmm2, (%r8,%rax,8)
	incq %rax
	cmpq %rsi, %rax
	jb .Lp2_tail_loop

.Lp2_next:
	addq %r10, %rdx			# advance to next row of A
	decq %r13
	jnz .Lp2_row
.Lp2_rows_done:

	vzeroupper
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	ret

	.size atax, .-atax

	.section .note.GNU-stack,"",@progbits
