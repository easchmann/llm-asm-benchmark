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
	mov		%rax, %r8
	leaq	(,%rcx,8), %r8
	movq	(%r8), %r11		# r11 = key

	# j = i - 1
	dec		%rcx
	mov		%rcx, %rdx		# rdx = j

	# While j >= 0 and a[j] > key
.Linner_loop:
	cmp		$0, %rdx
	jl		.Linner_done	# j < 0, exit
	# Load a[j]
	leaq	(,%rdx,8), %r8
	leaq	(%rax,%r8), %r8
	cmpq	%r11, (%r8)	# a[j] > key?
	jle		.Linner_done
	# a[j+1] = a[j]
	leaq	(,%rdx,8), %r8
	addq	$8, %r8
	movq	(%rax,%rdx,8), (%rax,%r8)
	dec		%rdx
	jmp		.Linner_loop

.Linner_done:
	# a[j+1] = key
	# j+1 = rdx + 1
	leaq	(,%rdx,8), %r8
	addq	$8, %r8
	movq	%r11, (%rax,%r8)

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
