	.text
	.globl	sort8
	.type	sort8, @function
sort8:
	# rdi = n (positive multiple of 8), rsi = a
	shr	$3, %rdi		# rdi = number of groups (n / 8)

group_loop:
	# Insertion sort of the 8 longs at %rsi.
	mov	$1, %rcx		# i = 1
outer:
	mov	(%rsi,%rcx,8), %rax	# key = a[i]
	lea	-1(%rcx), %rdx		# j = i - 1
inner:
	test	%rdx, %rdx
	js	insert			# j < 0: insert at position 0
	mov	(%rsi,%rdx,8), %r8	# r8 = a[j]
	cmp	%rax, %r8		# compare a[j] (r8) with key (rax)
	jle	insert			# a[j] <= key: insert at j+1
	mov	%r8, 8(%rsi,%rdx,8)	# a[j+1] = a[j]
	dec	%rdx
	jmp	inner
insert:
	mov	%rax, 8(%rsi,%rdx,8)	# a[j+1] = key
	inc	%rcx
	cmp	$8, %rcx
	jl	outer

	add	$64, %rsi		# next group of 8 longs
	dec	%rdi
	jnz	group_loop
	ret
	.size	sort8, .-sort8

	.section .note.GNU-stack,"",@progbits
