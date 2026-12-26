# void sort8(long n, long *a)
# Sorts each group of 8 consecutive longs in ascending order, in place.
# n is a positive multiple of 8.

	.text
	.globl sort8
sort8:
	# rdi = n, rsi = a
	movq	%rdi, %rdi
	shrq	$3, %rdi		# rdi = number of groups (n / 8)
	testq	%rdi, %rdi
	je	.Ldone			# no groups -> done (n is positive, but be safe)

.Lgroup_loop:
	# Sort the 8 elements at (%rsi) .. 56(%rsi) with insertion sort.
	# i = 1 .. 7
	movq	$1, %rcx		# rcx = i (outer index)
.Louter:
	cmpq	$8, %rcx
	jge	.Lgroup_done

	# key = a[i]
	movq	(%rsi,%rcx,8), %rax	# rax = key
	leaq	-1(%rcx), %rdx		# rdx = j = i - 1
.Linner:
	testq	%rdx, %rdx
	js	.Linsert		# j < 0 -> stop
	movq	(%rsi,%rdx,8), %r8	# r8 = a[j]
	cmpq	%rax, %r8
	jle	.Linsert		# a[j] <= key -> stop
	# a[j] > key: shift up
	movq	%r8, 8(%rsi,%rdx,8)	# a[j+1] = a[j]
	decq	%rdx
	jmp	.Linner

.Linsert:
	# a[j+1] = key ; j+1 = rdx+1
	movq	%rax, 8(%rsi,%rdx,8)
	incq	%rcx
	jmp	.Louter

.Lgroup_done:
	addq	$64, %rsi		# advance to next group
	decq	%rdi
	jnz	.Lgroup_loop

.Ldone:
	ret
