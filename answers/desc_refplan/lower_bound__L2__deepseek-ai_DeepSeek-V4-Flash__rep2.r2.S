.globl lower_bound
lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    pushq   %r12             # save callee-saved register
    # r9 = mid, r10 = key, r11 = lo, rax = hi, r12 = temp

    test    %rdx, %rdx
    je      .Ldone

.Lkey_loop:
    movq    (%rcx), %r10    # key = *keys
    xorl    %r11d, %r11d    # lo = 0
    movq    %rdi, %rax      # hi = n

.Lsearch:
    cmpq    %rax, %r11      # lo < hi ?
    jae     .Lstore

    leaq    (%r11,%rax), %r9
    shrq    %r9             # r9 = mid = (lo + hi) >> 1

    movq    (%rsi,%r9,8), %r12   # r12 = sorted[mid]
    cmpq    %r10, %r12
    jl      .Lset_lo
    movq    %r9, %rax       # hi = mid
    jmp     .Lsearch

.Lset_lo:
    leaq    1(%r9), %r11    # lo = mid + 1
    jmp     .Lsearch

.Lstore:
    movq    %r11, (%r8)     # *idx = lo
    addq    $8, %rcx        # keys++
    addq    $8, %r8         # idx++
    decq    %rdx
    jnz     .Lkey_loop

.Ldone:
    popq    %r12             # restore callee-saved register
    ret
