	.text
	.globl	sort8
	.type	sort8, @function
sort8:
	# rdi = n, rsi = a
	# Turn n into the number of complete groups of 8 elements.
	shrq	$3, %rdi
	testq	%rdi, %rdi
	je	.Lsort8_done

.Lsort8_group:
	# Insertion sort of the 8 elements at (%rsi) .. (%rsi)+56.
	movl	$1, %ecx		# i = 1

.Lsort8_i:
	movq	(%rsi,%rcx,8), %rax	# key = a[i]
	leaq	-1(%rcx), %rdx		# j = i - 1

.Lsort8_j:
	testq	%rdx, %rdx
	js	.Lsort8_insert		# j < 0 -> insert key at a[j+1]
	movq	(%rsi,%rdx,8), %r8	# r8 = a[j]
	cmpq	%rax, %r8		# signed compare a[j] vs key
	jle	.Lsort8_insert		# a[j] <= key -> insert key here
	movq	%r8, 8(%rsi,%rdx,8)	# a[j+1] = a[j]
	decq	%rdx
	jmp	.Lsort8_j

.Lsort8_insert:
	movq	%rax, 8(%rsi,%rdx,8)	# a[j+1] = key

	incq	%rcx
	cmpq	$8, %rcx
	jne	.Lsort8_i

	addq	$64, %rsi		# next group of 8 elements
	decq	%rdi
	jnz	.Lsort8_group

.Lsort8_done:
	ret

	.size	sort8, .-sort8

	.section .note.GNU-stack,"",@progbits
