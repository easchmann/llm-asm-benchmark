/* void sort8(long n, long *a)
 * rdi = n (positive multiple of 8), rsi = a
 * Sorts each group of 8 consecutive longs in ascending (signed) order
 * using insertion sort.  Uses only caller-saved registers, no stack.
 */

	.text
	.globl	sort8
	.type	sort8, @function
sort8:
	shr	$3, %rdi		# rdi = number of groups (n / 8)

.Lgroup_loop:
	test	%rdi, %rdi
	jle	.Ldone			# no groups left -> return

	mov	$1, %rcx		# i = 1
.Louter:
	cmp	$8, %rcx
	jge	.Louter_done		# i == 8 -> this group is sorted

	mov	(%rsi,%rcx,8), %rax	# key = a[i]
	lea	-1(%rcx), %rdx		# j = i - 1
.Linner:
	test	%rdx, %rdx
	js	.Linsert		# j < 0 -> key goes to a[0]
	mov	(%rsi,%rdx,8), %r8	# r8 = a[j]
	cmp	%rax, %r8
	jle	.Linsert		# a[j] <= key (signed) -> stop
	mov	%r8, 8(%rsi,%rdx,8)	# a[j+1] = a[j]
	dec	%rdx			# j--
	jmp	.Linner
.Linsert:
	mov	%rax, 8(%rsi,%rdx,8)	# a[j+1] = key
	inc	%rcx			# i++
	jmp	.Louter

.Louter_done:
	add	$64, %rsi		# advance to next group (8 * 8 bytes)
	dec	%rdi
	jmp	.Lgroup_loop

.Ldone:
	ret
	.size	sort8, .-sort8

	.section .note.GNU-stack,"",@progbits
