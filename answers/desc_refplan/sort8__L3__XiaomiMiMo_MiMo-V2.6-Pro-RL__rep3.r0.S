/*
 * void sort8(long n, long *a);
 *
 * Sorts every consecutive group of 8 elements of a into ascending order,
 * in place.  n is a positive multiple of 8.
 *
 * System V AMD64 ABI:  n in %rdi, a in %rsi.  Only caller-saved registers
 * are used (%rdi, %rsi, %rdx, %rcx, %rax, %r8), so nothing needs saving.
 *
 * Per group of 8 elements a plain insertion sort is used (i = 1..7):
 *     key = a[i];  j = i-1;
 *     while (j >= 0 && a[j] > key) { a[j+1] = a[j]; j--; }
 *     a[j+1] = key;
 * The element comparison is signed (a[j] is compared against the key with
 * CMPQ %rax,%r8 followed by JLE, so equal elements are never moved and the
 * loop never dereferences an index outside the current group).
 */

	.file	"sort8.S"
	.text
	.globl	sort8
	.type	sort8, @function

sort8:
	shrq	$3, %rdi		# %rdi = number of 8-element groups

	.p2align 4,,15
.Lgroup:				# ---- for each group of 8 ----
	testq	%rdi, %rdi
	je	.Ldone

	movq	$1, %rcx		# i = 1
.Li:					# ---- insertion loop (i = 1..7) ----
	movq	(%rsi,%rcx,8), %rax	# key = a[i]
	movq	%rcx, %rdx
	decq	%rdx			# j = i - 1

	.p2align 4,,7
.Lj:					# ---- shift larger elements right ----
	testq	%rdx, %rdx		# j >= 0 ?
	js	.Linsert			# no  -> insert key at j+1
	movq	(%rsi,%rdx,8), %r8	# r8 = a[j]
	cmpq	%rax, %r8		# a[j] ? key  (signed)
	jle	.Linsert		# a[j] <= key -> insert at j+1
	movq	%r8, 8(%rsi,%rdx,8)	# a[j+1] = a[j]
	decq	%rdx			# j--
	jmp	.Lj

.Linsert:
	incq	%rdx			# j + 1
	movq	%rax, (%rsi,%rdx,8)	# a[j+1] = key
	incq	%rcx			# i++
	cmpq	$8, %rcx
	jl	.Li

	addq	$64, %rsi		# advance to the next group
	decq	%rdi
	jmp	.Lgroup

.Ldone:
	ret

	.size	sort8, .-sort8

	.section	.note.GNU-stack,"",@progbits
