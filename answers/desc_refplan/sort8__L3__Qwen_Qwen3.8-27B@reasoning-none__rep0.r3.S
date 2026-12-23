	.file	"sort8.S"
	.globl	sort8
	.type	sort8, @function

sort8:
	# rdi = n, rsi = a
	# Convert n to number of groups: n / 8 = n >> 3
	shr		$3, %rdi
	cmp		$0, %rdi
	je		.Ldone

.Lgroup_loop:
	mov		%rsi, %rax		# rax = base pointer for this group
	# Now sort 8 elements starting at rax using insertion sort
	# Elements at rax + 8*0, rax + 8*1, ..., rax + 8*7

	# i = 1
	mov		$1, %rcx
.Louter_loop:
	# key = a[i]
	leaq	(%rax,%rcx,8), %r8
	movq	(%r8), %r11		# r11 = key

	# j = i - 1
	mov		%rcx, %rdx		# rdx = j = i
	dec		%rdx			# rdx = i - 1

	# While j >= 0 and a[j] > key
.Linner_loop:
	cmp		$0, %rdx
	jl		.Linner_done	# j < 0, exit
	# Load a[j] and compare with key
	movq	(%rax,%rdx,8), %r10	# r10 = a[j]
	cmpq	%r11, %r10		# a[j] > key?
	jle		.Linner_done	# if a[j] <= key, stop
	# a[j+1] = a[j]
	leaq	(%rax,%rdx,8), %r8
	addq	$8, %r8
	movq	%r10, (%r8)
	dec		%rdx
	jmp		.Linner_loop

.Linner_done:
	# a[j+1] = key
	leaq	(%rax,%rdx,8), %r8
	addq	$8, %r8
	movq	%r11, (%r8)

	# Next i
	inc		%rcx
	cmp		$8, %rcx
	jl		.Louter_loop

	# Advance to next group
	addq	$64, %rsi
	dec		%rdi
	jne		.Lgroup_loop

.Ldone:
	ret
	.size	sort8, .-sort8
