    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    # r11 = lo, rax = hi, r9 = mid, r10 = key

    testq $1, %rdx
    jz .Ldone

.Louter:
    movq (%rcx), %r10       # r10 = current key
    xorq %r11, %r11         # lo = 0
    movq %rdi, %rax         # hi = n

.Lsearch:
    cmpq %r11, %rax
    jae .Lsearch_done
    # mid = lo + (hi - lo) / 2
    leaq (%r11,%rax), %r9
    shrq $1, %r9
    # r9 = mid
    leaq (%rsi,%r9,8), %rax
    movq (%rax), %rax       # rax = sorted[mid]
    cmpq %r10, %rax
    jge .Lsearch_hi
    # sorted[mid] < key, so lo = mid + 1
    movq %r9, %r11
    incq %r11
    jmp .Lsearch

.Lsearch_hi:
    # sorted[mid] >= key, so hi = mid
    movq %r9, %rax
    jmp .Lsearch

.Lsearch_done:
    # r11 = answer
    movq %r11, (%r8)
    addq $8, %rcx
    addq $8, %r8
    decq %rdx
    jnz .Louter

.Ldone:
    ret
