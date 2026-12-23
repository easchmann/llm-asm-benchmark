	.text
	.globl	sort8
	.type	sort8, @function

# void sort8(long n, long *a)
#  rdi = n (positive multiple of 8), rsi = a
#  Sorts each block of 8 consecutive signed longs in place
#  using a scalar 8-element insertion sort.
#  Uses only caller-saved registers; no stack, no calls.
#
#  rdi -> remaining group count (n >> 3)
#  rsi -> pointer to current group, advanced 64 bytes per group
#  rcx -> outer index i (1..7)
#  rax -> key being inserted
#  rdx -> inner index j
#  r8  -> temporary holding a[j]

sort8:
	shrq	$3, %rdi		# group count = n / 8
	je	.Ldone			# no groups (guard; n > 0 per spec)

.Lgroup:
	movl	$1, %ecx		# i = 1 (movl zero-extends into rcx)

.Louter:
	movq	(%rsi,%rcx,8), %rax	# key = a[i]
	leaq	-1(%rcx), %rdx		# j = i - 1

.Linner:
	testq	%rdx, %rdx
	js	.Linsert		# stop when j < 0
	movq	(%rsi,%rdx,8), %r8	# temp = a[j]
	cmpq	%rax, %r8
	jle	.Linsert		# stop when a[j] <= key (signed)
	movq	%r8, 8(%rsi,%rdx,8)	# a[j+1] = a[j]
	decq	%rdx			# j--
	jmp	.Linner

.Linsert:
	movq	%rax, 8(%rsi,%rdx,8)	# a[j+1] = key
	incq	%rcx			# i++
	cmpq	$8, %rcx
	jb	.Louter			# while i < 8

	addq	$64, %rsi		# advance to next group of 8 longs
	decq	%rdi
	jnz	.Lgroup			# more groups?

.Ldone:
	ret
	.size	sort8, .-sort8
