    .text
    .globl lower_bound
    .type lower_bound,@function
lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    testq   %rdx, %rdx
    jle     .Ldone

.Lqloop:
    movq    (%rcx), %r10        # key = keys[t]
    xorq    %rax, %rax          # lo = 0
    movq    %rdi, %r11          # hi = n

.Lbsearch:
    cmpq    %r11, %rax          # lo < hi ?
    jge     .Lbsdone

    movq    %rax, %r9
    addq    %r11, %r9
    shrq    $1, %r9              # mid = (lo + hi) / 2   (lo,hi >= 0)

    cmpq    %r10, (%rsi,%r9,8)   # flags = sorted[mid] - key
    jl      .Lless               # sorted[mid] < key -> lo = mid + 1

    movq    %r9, %r11            # else hi = mid
    jmp     .Lbsearch

.Lless:
    leaq    1(%r9), %rax         # lo = mid + 1
    jmp     .Lbsearch

.Lbsdone:
    movq    %rax, (%r8)          # idx[t] = lo

    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jnz     .Lqloop

.Ldone:
    ret
    .size lower_bound, .-lower_bound
