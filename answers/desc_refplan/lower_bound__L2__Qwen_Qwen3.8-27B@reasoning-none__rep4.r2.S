	.globl lower_bound
	.type lower_bound, @function
lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    testq %rdx, %rdx
    jle .Ldone

.Lprocess_key:
    movq (%rcx), %r10         # r10 = key
    xorq %r11, %r11           # lo = 0
    movq %rdi, %rax           # hi = n
.Lsearch:
    cmpq %rax, %r11
    jge .Lstore
    # mid = (lo + hi) / 2
    movq %r11, %r9
    addq %rax, %r9
    sarq $1, %r9
    # Load sorted[mid]
    movq (%rsi, %r9, 8), %rcx
    # Compare: if sorted[mid] < key, lo = mid + 1, else hi = mid
    cmpq %r10, %rcx
    jae .Lhi_is_mid
    # sorted[mid] < key: lo = mid + 1
    addq $1, %r9
    movq %r9, %r11
    jmp .Lsearch
.Lhi_is_mid:
    movq %r9, %rax
    jmp .Lsearch
.Lstore:
    movq %r11, (%r8)
    addq $8, %rcx
    addq $8, %r8
    decq %rdx
    jg .Lprocess_key
.Ldone:
    ret
