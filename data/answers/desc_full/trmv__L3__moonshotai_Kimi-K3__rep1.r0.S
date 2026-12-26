	.text
	.p2align	4
	.globl	trmv
	.type	trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
#   rdi = n
#   rsi = L (row-major n x n, only lower triangle incl. diagonal is valid)
#   rdx = x
#   rcx = y
# y[i] = sum_{j=0..i} L[i*n + j] * x[j]

trmv:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	leaq	(,%rdi,8), %r12		# r12 = row stride in bytes = 8*n
	movq	%r12, %r15
	shlq	$2, %r15		# r15 = byte offset of 4 rows = 32*n
	xorl	%r8d, %r8d		# r8  = i (current row)
	movq	%rsi, %r9		# r9  = &L[i*n] (base of row i)

# ---------------- main loop: 4 rows per iteration ----------------
.Lblock_test:
	leaq	4(%r8), %rax
	cmpq	%rax, %rdi
	jl	.Lleftovers		# fewer than 4 rows remain

	leaq	(%r9,%r12), %rbx	# rbx = row i+1
	leaq	(%r9,%r12,2), %rbp	# rbp = row i+2
	leaq	(%rbx,%r12,2), %r13	# r13 = row i+3

	leaq	1(%r8), %r14
	andq	$-4, %r14		# r14 = (i+1) & ~3: vector width limit
					# (largest multiple of 4 <= shortest row length)

	vxorpd	%ymm0, %ymm0, %ymm0	# acc row i
	vxorpd	%ymm1, %ymm1, %ymm1	# acc row i+1
	vxorpd	%ymm2, %ymm2, %ymm2	# acc row i+2
	vxorpd	%ymm3, %ymm3, %ymm3	# acc row i+3
	xorl	%r11d, %r11d		# j = 0

.Lvec4_test:
	cmpq	%r14, %r11
	jge	.Lvec4_done
	vmovupd	(%rdx,%r11,8), %ymm4		# x[j..j+3]
	vmovupd	(%r9,%r11,8), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vmovupd	(%rbx,%r11,8), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1
	vmovupd	(%rbp,%r11,8), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2
	vmovupd	(%r13,%r11,8), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3
	addq	$4, %r11
	jmp	.Lvec4_test
.Lvec4_done:
	# here r11 == r14

	# ---- row i: horizontal sum + scalar tail (cols r14 .. i) ----
	vextractf128	$1, %ymm0, %xmm6
	vaddpd	%xmm6, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm6
	vaddsd	%xmm6, %xmm0, %xmm0
.Lt0:
	cmpq	%r8, %r11
	jg	.Lt0done
	vmovsd	(%r9,%r11,8), %xmm5
	vmovsd	(%rdx,%r11,8), %xmm7
	vmulsd	%xmm7, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm0, %xmm0
	incq	%r11
	jmp	.Lt0
.Lt0done:
	vmovsd	%xmm0, (%rcx,%r8,8)		# y[i]

	# ---- row i+1: cols r14 .. i+1 ----
	leaq	1(%r8), %rax
	movq	%r14, %r11
	vextractf128	$1, %ymm1, %xmm6
	vaddpd	%xmm6, %xmm1, %xmm1
	vunpckhpd	%xmm1, %xmm1, %xmm6
	vaddsd	%xmm6, %xmm1, %xmm1
.Lt1:
	cmpq	%rax, %r11
	jg	.Lt1done
	vmovsd	(%rbx,%r11,8), %xmm5
	vmovsd	(%rdx,%r11,8), %xmm7
	vmulsd	%xmm7, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm1, %xmm1
	incq	%r11
	jmp	.Lt1
.Lt1done:
	vmovsd	%xmm1, (%rcx,%rax,8)		# y[i+1]

	# ---- row i+2: cols r14 .. i+2 ----
	leaq	2(%r8), %rax
	movq	%r14, %r11
	vextractf128	$1, %ymm2, %xmm6
	vaddpd	%xmm6, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm6
	vaddsd	%xmm6, %xmm2, %xmm2
.Lt2:
	cmpq	%rax, %r11
	jg	.Lt2done
	vmovsd	(%rbp,%r11,8), %xmm5
	vmovsd	(%rdx,%r11,8), %xmm7
	vmulsd	%xmm7, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2
	incq	%r11
	jmp	.Lt2
.Lt2done:
	vmovsd	%xmm2, (%rcx,%rax,8)		# y[i+2]

	# ---- row i+3: cols r14 .. i+3 ----
	leaq	3(%r8), %rax
	movq	%r14, %r11
	vextractf128	$1, %ymm3, %xmm6
	vaddpd	%xmm6, %xmm3, %xmm3
	vunpckhpd	%xmm3, %xmm3, %xmm6
	vaddsd	%xmm6, %xmm3, %xmm3
.Lt3:
	cmpq	%rax, %r11
	jg	.Lt3done
	vmovsd	(%r13,%r11,8), %xmm5
	vmovsd	(%rdx,%r11,8), %xmm7
	vmulsd	%xmm7, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3
	incq	%r11
	jmp	.Lt3
.Lt3done:
	vmovsd	%xmm3, (%rcx,%rax,8)		# y[i+3]

	addq	$4, %r8
	addq	%r15, %r9
	jmp	.Lblock_test

# ---------------- leftover rows (1..3) ----------------
.Lleftovers:
	cmpq	%r8, %rdi
	jle	.Ldone
	leaq	1(%r8), %r10			# r10 = i+1 = row length
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	xorl	%r11d, %r11d

.Lv8:						# 8 columns per iteration
	leaq	8(%r11), %rax
	cmpq	%r10, %rax
	jg	.Lv4
	vmovupd	(%rdx,%r11,8), %ymm4
	vmovupd	32(%rdx,%r11,8), %ymm5
	vmovupd	(%r9,%r11,8), %ymm6
	vmovupd	32(%r9,%r11,8), %ymm7
	vmulpd	%ymm4, %ymm6, %ymm6
	vmulpd	%ymm5, %ymm7, %ymm7
	vaddpd	%ymm6, %ymm0, %ymm0
	vaddpd	%ymm7, %ymm1, %ymm1
	addq	$8, %r11
	jmp	.Lv8
.Lv4:						# 4 more columns if possible
	leaq	4(%r11), %rax
	cmpq	%r10, %rax
	jg	.Lreduce
	vmovupd	(%rdx,%r11,8), %ymm4
	vmovupd	(%r9,%r11,8), %ymm6
	vmulpd	%ymm4, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm0, %ymm0
	addq	$4, %r11
.Lreduce:
	vaddpd	%ymm1, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm6
	vaddpd	%xmm6, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm6
	vaddsd	%xmm6, %xmm0, %xmm0
.Lscalar:					# remaining 0..3 columns
	cmpq	%r10, %r11
	jge	.Lstore
	vmovsd	(%r9,%r11,8), %xmm5
	vmovsd	(%rdx,%r11,8), %xmm7
	vmulsd	%xmm7, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm0, %xmm0
	incq	%r11
	jmp	.Lscalar
.Lstore:
	vmovsd	%xmm0, (%rcx,%r8,8)		# y[i]
	incq	%r8
	addq	%r12, %r9
	jmp	.Lleftovers

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	trmv, .-trmv
	.section	.note.GNU-stack,"",@progbits
