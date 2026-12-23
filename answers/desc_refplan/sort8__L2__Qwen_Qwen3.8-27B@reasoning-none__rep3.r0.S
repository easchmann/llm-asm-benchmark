	.text
	.globl sort8
	.type sort8, @function

sort8:
	# rdi = n, rsi = a
	shr	$3, %rdi            # rdi = number of groups (n/8)

	test	%rdi, %rdi
	jz	L_done

	# Outer loop over groups
L_outer:
	# rsi points to start of current group
	# Insertion sort 8 elements at rsi[0..7]

	# i from 1 to 7
	mov	$1, %rbx            # i
L_i_start:
	# key = a[i]
	# offset = 8*i
	mov	%rbx, %r8
	shl	$3, %r8
	mov	(%rsi,%r8), %r8     # r8 = key

	# j = i - 1
	sub	$1, %rbx            # rbx = i-1 = j
	mov	%rbx, %rdx          # rdx = j

L_inner:
	# if j < 0, break
	cmp	$0, %rdx
	jl	L_place

	# check if a[j] > key (signed)
	# offset_j = 8*j
	mov	%rdx, %rax
	shl	$3, %rax
	mov	(%rsi,%rax), %rax   # a[j]
	cmp	%r8, %rax           # a[j] vs key
	jle	L_place              # if a[j] <= key, stop

	# a[j+1] = a[j]
	# offset_jplus1 = 8*(j+1)
	lea	(%rax,%rdx), %rax   # this is wrong, let me compute properly
	# Actually: offset for a[j+1] = 8*(rdx+1)
	mov	%rdx, %rax
	inc	%rax
	shl	$3, %rax
	mov	(%rsi,%rdx,8), %rax # a[j]
	mov	(%rsi,%rdx,8), %r9  # temp = a[j]
	# Wait, I need to be more careful. Let me compute offsets explicitly.
	# offset_j = 8*rdx
	# offset_jp1 = 8*(rdx+1)
	mov	%rdx, %rax
	shl	$3, %rax            # rax = 8*j
	lea	(8,%rax), %rax      # rax = 8*(j+1)
	# Move a[j] to a[j+1]
	mov	(%rsi,%rdx,8), %r9  # r9 = a[j]
	mov	%r9, (%rsi,%rax)    # a[j+1] = a[j]

	dec	%rdx                # j--
	jmp	L_inner

L_place:
	# a[j+1] = key
	# offset = 8*(rdx+1)
	mov	%rdx, %rax
	inc	%rax
	shl	$3, %rax
	mov	%r8, (%rsi,%rax)    # a[j+1] = key

	# Next i
	inc	%rbx
	cmp	$8, %rbx
	jl	L_i_start

	# Advance to next group
	add	$64, %rsi
	dec	%rdi
	jnz	L_outer

L_done:
	ret

	.size sort8, .-sort8
