	.globl lower_bound
	.text

lower_bound:
	push   %rbx
	push   %r12
	push   %r13
	push   %r14
	push   %r15

	mov    %rdi, %r12          # r12 = n
	mov    %rsi, %r13          # r13 = sorted
	mov    %rdx, %r14          # r14 = q
	mov    %rcx, %r15          # r15 = keys
	mov    %r8,  %rbx          # rbx = idx
	xor    %rcx, %rcx          # t = 0

.Louter:
	cmp    %r14, %rcx
	jae    .Lend

	mov    (%r15, %rcx, 8), %rax   # key = keys[t]
	xor    %r9, %r9                 # lo = 0
	mov    %r12, %r11               # hi = n

.Linner:
	# mid = lo + (hi - lo) / 2
	mov    %r11, %r10
	sub    %r9, %r10
	shr    $1, %r10
	add    %r9, %r10                 # r10 = mid

	mov    (%r13, %r10, 8), %r10   # r10 = sorted[mid]
	cmp    %rax, %r10
	jge    .Lhi_eq                  # sorted[mid] >= key -> hi = mid

	# lo = mid + 1
	add    $1, %r10
	mov    %r10, %r9
	jmp    .Lcheck

.Lhi_eq:
	mov    %r10, %r11               # hi = mid

.Lcheck:
	cmp    %r11, %r9
	jl     .Linner                  # if lo < hi, continue

	mov    %r9, (%rbx, %rcx, 8)   # idx[t] = lo
	inc    %rcx
	jmp    .Louter

.Lend:
	pop    %r15
	pop    %r14
	pop    %r13
	pop    %r12
	pop    %rbx
	ret
