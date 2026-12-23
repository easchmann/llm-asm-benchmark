	.file	"sort8.S"
	.text
	.globl	sort8
	.type	sort8, @function

sort8:
	push	%rbp
	mov	%rsp, %rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	# rdi = n, rsi = a
	mov	%rdi, %r12
	sar	%r12, 3          # r12 = n >> 3 (number of groups)
	mov	%rsi, %r13       # r13 = a (current pointer)

	jmp	.L2_outer_test

.L2_outer:
	# sort one group at r13 (8 elements, 64 bytes)
	mov	$1, %r14         # r14 = i

.L3_i_test:
	cmp	$7, %r14
	jg	.L4_next_group

	# key = a[i]
	lea	(%r13, %r14, 8), %r8
	mov	(%r8), %rax       # rax = key

	mov	%r14, %rcx
	sub	$1, %rcx          # rcx = j

.L5_j_test:
	cmp	$-1, %rcx
	jl	.L6_place_key

	# if a[j] > key, shift
	lea	(%r13, %rcx, 8), %rdx
	cmp	%rax, (%rdx)      # signed compare a[j] with key (rax)
	jle	.L6_place_key    # a[j] <= key, stop

	# a[j+1] = a[j]
	lea	(%r13, %rcx, 8), %rdx   # rdx = r13 + 8*j
	add	$8, %rdx                # rdx = r13 + 8*(j+1)
	mov	(%r13, %rcx, 8), (%rdx) # a[j+1] = a[j]

	dec	%rcx
	jmp	.L5_j_test

.L6_place_key:
	# a[j+1] = key
	add	$1, %rcx            # rcx = j + 1 (insertion position)
	lea	(%r13, %rcx, 8), %rdx
	mov	%rax, (%rdx)

	inc	%r14
	jmp	.L3_i_test

.L4_next_group:
	add	$64, %r13
.L2_outer_test:
	dec	%r12
	jg	.L2_outer

	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	ret

	.size	sort8, .-sort8
