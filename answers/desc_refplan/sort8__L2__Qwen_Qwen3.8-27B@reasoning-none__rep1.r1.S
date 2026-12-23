	.text
	.globl sort8
	.type sort8, @function

sort8:
	# rdi = n, rsi = a (pointer to first element)
	# n is a positive multiple of 8

	movq	%rdi, %r10
	shr	$3, %r10			# r10 = n/8 = number of groups

	cmpq	$0, %r10
	je		.Ldone

.Louter:
	# rsi = &a[8*g], sort 8 elements in [rsi, rsi+56]
	# Insertion sort:
	# for i = 1 to 7:
	#   key = a[i]
	#   j = i - 1
	#   while j >= 0 and a[j] > key:
	#     a[j+1] = a[j]
	#     j--
	#   a[j+1] = key

	movq	$1, %rcx			# i = 1

.Li_loop:
	cmpq	$7, %rcx
	jg		.Li_end

	# key = a[i] = *(rsi + 8*i)
	movq	%rcx, %rax
	movq	$8, %rdx
	imulq	%rcx, %rdx		# rdx = 8*i
	movq	(%rsi, %rdx, 1), %rax	# rax = key

	# j = i - 1
	decq	%rcx
	movq	%rcx, %rdx		# rdx = j

.Lj_loop:
	cmpq	$0, %rdx
	jl		.Lj_end			# j < 0, break

	# a[j] = *(rsi + 8*j)
	movq	%rdx, %r8
	movq	$8, %r9
	imulq	%r8, %r9		# r9 = 8*j
	movq	(%rsi, %r9, 1), %r8	# r8 = a[j]

	# if a[j] <= key, stop
	cmpq	%rax, %r8
	jle		.Lj_end

	# a[j+1] = a[j]
	# a[j+1] is at rsi + 8*(j+1) = rsi + 8*j + 8
	addq	$8, %r9			# r9 = 8*j + 8 = 8*(j+1)
	movq	%r8, (%rsi, %r9, 1)	# a[j+1] = a[j]

	# j--
	decq	%rdx
	jmp		.Lj_loop

.Lj_end:
	# a[j+1] = key
	# j+1 offset = 8*(j+1) = 8*j + 8
	movq	%rdx, %r8
	movq	$8, %r9
	imulq	%r8, %r9		# r9 = 8*j
	addq	$8, %r9			# r9 = 8*j + 8
	movq	%rax, (%rsi, %r9, 1)	# a[j+1] = key

	# i++
	incq	%rcx
	jmp		.Li_loop

.Li_end:
	# Next group
	addq	$64, %rsi
	decq	%r10
	jne		.Louter

.Ldone:
	ret

	.size sort8, .-sort8
