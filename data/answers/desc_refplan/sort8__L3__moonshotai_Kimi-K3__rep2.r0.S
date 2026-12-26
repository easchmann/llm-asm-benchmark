	.text
	.globl	sort8
	.type	sort8, @function

# void sort8(long n, long *a)
#   rdi = n (positive multiple of 8), rsi = a
# Sorts each consecutive group of 8 signed 64-bit elements ascending, in place.
# Uses only caller-saved registers; no stack usage.

sort8:
	shr	$3, %rdi		# rdi = number of groups (n / 8)

.Lgroup_loop:
	mov	$1, %ecx		# i = 1 (rcx also zero-extended for addressing)

.Louter:				# for i = 1 .. 7
	mov	(%rsi,%rcx,8), %rax	# key = a[i]
	lea	-1(%rcx), %rdx		# j = i - 1

.Linner:				# while (j >= 0 && a[j] > key)
	test	%rdx, %rdx
	js	.Linsert		# j < 0 -> stop
	mov	(%rsi,%rdx,8), %r8	# r8 = a[j]
	cmp	%rax, %r8		# signed compare a[j] with key
	jle	.Linsert		# a[j] <= key -> stop
	mov	%r8, 8(%rsi,%rdx,8)	# a[j+1] = a[j]
	dec	%rdx			# j--
	jmp	.Linner

.Linsert:
	mov	%rax, 8(%rsi,%rdx,8)	# a[j+1] = key
	inc	%rcx			# i++
	cmp	$8, %rcx
	jl	.Louter			# i < 8

	add	$64, %rsi		# next group (8 * 8 bytes)
	dec	%rdi
	jnz	.Lgroup_loop

	ret
	.size	sort8, .-sort8

	.section .note.GNU-stack,"",@progbits
