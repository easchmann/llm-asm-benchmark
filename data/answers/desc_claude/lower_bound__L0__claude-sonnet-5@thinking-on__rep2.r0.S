.text
.globl lower_bound
.type lower_bound,@function
lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    pushq   %rbx

    testq   %rdx, %rdx
    jle     .Ldone

    xorq    %r9, %r9              # t = 0

.Louter:
    xorq    %rax, %rax            # lo = 0
    movq    %rdi, %r10            # hi = n
    movq    (%rcx,%r9,8), %r11    # key = keys[t]

.Linner:
    cmpq    %r10, %rax            # lo < hi ?
    jge     .Lstore

    movq    %r10, %rbx
    subq    %rax, %rbx            # rbx = hi - lo
    sarq    $1, %rbx              # rbx = (hi - lo) / 2   (hi>=lo>=0, safe)
    addq    %rax, %rbx            # rbx = mid = lo + (hi-lo)/2

    cmpq    %r11, (%rsi,%rbx,8)   # sorted[mid] - key
    jl      .Llower

    movq    %rbx, %r10            # hi = mid
    jmp     .Linner

.Llower:
    leaq    1(%rbx), %rax         # lo = mid + 1
    jmp     .Linner

.Lstore:
    movq    %rax, (%r8,%r9,8)     # idx[t] = lo

    incq    %r9
    cmpq    %rdx, %r9
    jl      .Louter

.Ldone:
    popq    %rbx
    ret

.size lower_bound, .-lower_bound
