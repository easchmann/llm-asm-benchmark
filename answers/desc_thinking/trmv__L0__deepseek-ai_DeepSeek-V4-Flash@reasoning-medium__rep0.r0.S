/* trmv: y[i] = sum_{j=0..i} L[i*n+j] * x[j]
   AT&T syntax, x86-64, System V, AVX2 */
	.text
	.globl	trmv
	.type	trmv, @function

trmv:
	# rdi = n, rsi = L, rdx = x, rcx = y
	pushq	%rbx			# save callee-saved register

	# We will use:
	#   r8  = i (0 .. n-1)
	#   r9  = len = i+1
	#   r10 = j
	#   r11 = current L row pointer
	#   rax = scratch
	#   rbx = vector loop limit (len-4)
	xorl	%r8d, %r8d		# i = 0

.Louter:
	# if i >= n, done
	cmpq	%rdi, %r8
	jge	.Ldone

	# len = i+1
	leaq	1(%r8), %r9

	# compute row_ptr = L + i*n*8
	movq	%r8, %rax		# rax = i
	imulq	%rdi, %rax		# rax = i*n
	shlq	$3, %rax		# rax = i*n*8
	addq	%rsi, %rax		# rax = &L[i*n]
	movq	%rax, %r11		# r11 = row pointer

	# scalar sum = 0
	vxorpd	%xmm0, %xmm0, %xmm0

	# vector accumulator = 0
	vxorpd	%ymm1, %ymm1, %ymm1

	# set j = 0 for vector loop
	xorl	%r10d, %r10d

	# if len >= 4, use vector loop; else skip to scalar
	movq	%r9, %rbx
	subq	$4, %rbx		# rbx = len-4
	jl	.Lscalar_loop		# if len < 4, skip vector loop

	# vector loop processing 4 doubles at a time
.Lvec_loop:
	# check if j <= len-4 (i.e. j+4 <= len)
	cmpq	%rbx, %r10
	jg	.Lvec_end

	# load 4 doubles from L row
	vmovupd	(%r11), %ymm2
	# load 4 doubles from x
	leaq	(%rdx,%r10,8), %rax
	vmovupd	(%rax), %ymm3

	# ymm1 += L[...] * x[...]
	vmulpd	%ymm2, %ymm3, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1

	# advance pointers and j
	addq	$32, %r11		# 4 doubles * 8 bytes
	addq	$4, %r10
	jmp	.Lvec_loop

.Lvec_end:
	# reduce ymm1 to a single double and add to xmm0
	vperm2f128	$0x01, %ymm1, %ymm1, %ymm2
	vaddpd		%ymm2, %ymm1, %ymm1
	vextractf128	$0, %ymm1, %xmm2
	vhaddpd		%xmm2, %xmm2, %xmm2
	vaddsd		%xmm2, %xmm0, %xmm0

	# scalar remainder loop (j..len-1)
.Lscalar_loop:
	cmpq	%r9, %r10
	jge	.Lstore

	vmovsd	(%r11), %xmm2
	leaq	(%rdx,%r10,8), %rax
	vmovsd	(%rax), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	addq	$8, %r11
	incq	%r10
	jmp	.Lscalar_loop

.Lstore:
	# store y[i] = sum
	leaq	(%rcx,%r8,8), %rax
	vmovsd	%xmm0, (%rax)

	# next i
	incq	%r8
	jmp	.Louter

.Ldone:
	vzeroupper			# clear upper 128 bits of ymm registers
	popq	%rbx			# restore callee-saved
	ret

	.size	trmv, .-trmv
	.section	.note.GNU-stack,"",@progbits
