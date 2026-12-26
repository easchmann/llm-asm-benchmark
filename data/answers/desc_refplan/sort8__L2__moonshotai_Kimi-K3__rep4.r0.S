	.text
	.globl	sort8
	.type	sort8, @function
sort8:
	shr	$3, %rdi		# rdi = number of groups (n / 8)
	jz	.done			# safety check; n is a positive multiple of 8
.group:
	mov	$1, %rcx		# i = 1
.outer:
	mov	(%rsi,%rcx,8), %rax	# key = a[i]
	lea	-1(%rcx), %rdx		# j = i - 1
.inner:
	cmp	%rax, (%rsi,%rdx,8)	# is a[j] > key? (signed)
	jle	.insert			# if a[j] <= key, stop scanning
	mov	(%rsi,%rdx,8), %r8
	mov	%r8, 8(%rsi,%rdx,8)	# a[j+1] = a[j]
	sub	$1, %rdx		# j--
	jns	.inner			# repeat while j >= 0
.insert:
	mov	%rax, 8(%rsi,%rdx,8)	# a[j+1] = key
	add	$1, %rcx		# i++
	cmp	$8, %rcx
	jne	.outer
	add	$64, %rsi		# advance to next group (8 * 8 bytes)
	sub	$1, %rdi		# one fewer group to process
	jne	.group
.done:
	ret
	.size	sort8, .-sort8
	.section	.note.GNU-stack,"",@progbits
