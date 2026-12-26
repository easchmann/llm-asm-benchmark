.globl lower_bound
lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    test %rdx, %rdx
    jz .Ldone

.Lkey_loop:
    movq (%rcx), %r10          # r10 = *keys
    xorl %r11d, %r11d          # lo = 0
    movq %rdi, %rax            # hi = n

.Lsearch_loop:
    cmpq %rax, %r11
    jge .Lstore               # if lo >= hi, done search

    leaq (%r11,%rax), %r9
    shrq $1, %r9              # mid = (lo + hi) >> 1

    movq (%rsi,%r9,8), %r12   # r12 = sorted[mid]
    cmpq %r10, %r12
    jl .Lset_lo               # if sorted[mid] < key -> lo = mid+1
    movq %r9, %rax            # else hi = mid
    jmp .Lsearch_loop

.Lset_lo:
    leaq 1(%r9), %r11         # lo = mid + 1
    jmp .Lsearch_loop

.Lstore:
    movq %r11, (%r8)          # *idx = lo
    addq $8, %rcx             # keys++
    addq $8, %r8              # idx++
    decq %rdx
    jnz .Lkey_loop

.Ldone:
    ret
