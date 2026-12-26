.globl lower_bound
.text

lower_bound:
    # System V: rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx
    testq  %rdx, %rdx
    jz     .Lreturn

.Louter:
    movq   (%rcx), %r10          # r10 = current key
    xorl   %r11d, %r11d          # lo = 0
    movq   %rdi, %rax            # hi = n

.Lsearch:
    cmpq   %rax, %r11
    jge    .Lstore

    movq   %r11, %r9
    addq   %rax, %r9
    shrq   %r9                  # mid = (lo + hi) >> 1

    leaq   (%rsi,%r9,8), %r12   # address of sorted[mid]
    movq   (%r12), %r13
    cmpq   %r10, %r13
    jl     .Lgreater

    # sorted[mid] >= key, set hi = mid
    movq   %r9, %rax
    jmp    .Lsearch

.Lgreater:
    # sorted[mid] < key, set lo = mid+1
    leaq   1(%r9), %r11
    jmp    .Lsearch

.Lstore:
    movq   %r11, (%r8)          # idx[t] = lo
    addq   $8, %rcx
    addq   $8, %r8
    decq   %rdx
    jnz    .Louter

.Lreturn:
    ret
