    .text
    .globl lower_bound

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
lower_bound:
    pushq   %r12                # preserve callee-saved register
    testq   %rdx, %rdx          # if q == 0
    jz      .Ldone

.Lkey_loop:
    movq    (%rcx), %r10        # r10 = *keys (key)
    xorl    %r11d, %r11d        # lo = 0
    movq    %rdi, %rax          # hi = n

.Lsearch:
    cmpq    %rax, %r11          # while lo < hi
    jge     .Lstore             # if lo >= hi, done

    leaq    (%r11, %rax), %r9
    shrq    %r9                 # r9 = mid

    movq    (%rsi, %r9, 8), %r12 # r12 = sorted[mid]
    cmpq    %r10, %r12
    jge     .Lhi_left           # if sorted[mid] >= key, hi = mid
    leaq    1(%r9), %r11        # else lo = mid + 1
    jmp     .Lsearch

.Lhi_left:
    movq    %r9, %rax           # hi = mid
    jmp     .Lsearch

.Lstore:
    movq    %r11, (%r8)         # *idx = lo
    addq    $8, %rcx            # keys++
    addq    $8, %r8             # idx++
    decq    %rdx                # q--
    jnz     .Lkey_loop

.Ldone:
    popq    %r12                # restore callee-saved register
    ret
