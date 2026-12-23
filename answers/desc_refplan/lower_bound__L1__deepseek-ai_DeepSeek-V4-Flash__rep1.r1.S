.globl lower_bound
lower_bound:
    # System V: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    testq %rdx, %rdx
    jle .Lreturn              # if q <= 0, nothing to do

.Louter_loop:
    # Load current key
    movq (%rcx), %r10         # r10 = keys[t]

    # Binary search: lo=0, hi=n
    xorl %r11d, %r11d         # r11 = lo = 0
    movq %rdi, %rax           # rax = hi = n

.Lbsearch:
    cmpq %rax, %r11           # while lo < hi
    jge .Lstore

    leaq (%r11, %rax), %r9
    shrq $1, %r9              # r9 = mid = (lo + hi) / 2

    cmpq %r10, (%rsi, %r9, 8) # sorted[mid] < key ?
    jge .Lset_hi              # if sorted[mid] >= key, hi = mid

    # sorted[mid] < key: lo = mid + 1
    leaq 1(%r9), %r11
    jmp .Lbsearch

.Lset_hi:
    movq %r9, %rax            # hi = mid
    jmp .Lbsearch

.Lstore:
    # idx[t] = lo
    movq %r11, (%r8)

    # advance pointers
    addq $8, %rcx
    addq $8, %r8
    decq %rdx
    jnz .Louter_loop

.Lreturn:
    ret
