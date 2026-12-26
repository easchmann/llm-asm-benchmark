	.text
	.globl	prefix_sum
	.type	prefix_sum, @function

# void prefix_sum(long n /*rdi*/, const long *a /*rsi*/, long *out /*rdx*/)
#
# AVX2 strategy: scan 4 longs per iteration inside a 256-bit vector
# (Kogge-Stone style), then add a broadcast carry (ymm2) that chains
# the running total between iterations.  A scalar loop handles the
# remaining n % 4 elements.  No calls, no stack usage, callee-saved
# registers untouched.

prefix_sum:
	vpxor	%ymm2, %ymm2, %ymm2	# ymm2 = carry broadcast, starts at 0
	vmovdqa	mask0(%rip), %ymm3	# ymm3 = [0,-1,-1,-1] qword mask
	movq	%rdi, %r8
	andq	$-4, %r8		# r8 = n rounded down to a multiple of 4
	xorl	%ecx, %ecx		# rcx = i = 0
	jmp	.Lcheck_vec		# skip vector loop if r8 == 0

	.p2align 4
.Lvec_loop:
	vmovdqu	(%rsi,%rcx,8), %ymm0	# ymm0 = a[i..i+3] = [e0,e1,e2,e3]
	vpermq	$0x90, %ymm0, %ymm1	# ymm1 = [e0,e0,e1,e2]
	vpand	%ymm3, %ymm1, %ymm1	# ymm1 = [0,e0,e1,e2]
	vpaddq	%ymm1, %ymm0, %ymm0	# ymm0 = [e0, e0+e1, e1+e2, e2+e3]
	vperm2i128 $0x08, %ymm0, %ymm0, %ymm1
					# ymm1 = [0, 0, e0, e0+e1]
	vpaddq	%ymm1, %ymm0, %ymm0	# ymm0 = in-vector prefix sums
	vpaddq	%ymm2, %ymm0, %ymm0	# add carry from previous blocks
	vmovdqu	%ymm0, (%rdx,%rcx,8)	# out[i..i+3] = prefix sums
	vpermq	$0xFF, %ymm0, %ymm2	# ymm2 = broadcast new total (element 3)
	addq	$4, %rcx
.Lcheck_vec:
	cmpq	%r8, %rcx
	jb	.Lvec_loop

	vmovq	%xmm2, %rax		# rax = running total (lane 0 of ymm2)
	jmp	.Lcheck_tail

	.p2align 4
.Ltail_loop:
	addq	(%rsi,%rcx,8), %rax	# rax += a[i]
	movq	%rax, (%rdx,%rcx,8)	# out[i] = rax
	addq	$1, %rcx
.Lcheck_tail:
	cmpq	%rdi, %rcx
	jb	.Ltail_loop

	vzeroupper
	ret
	.size	prefix_sum, .-prefix_sum

	.section .rodata
	.p2align 5
mask0:
	.quad	0
	.quad	-1
	.quad	-1
	.quad	-1

	.section .note.GNU-stack,"",@progbits
