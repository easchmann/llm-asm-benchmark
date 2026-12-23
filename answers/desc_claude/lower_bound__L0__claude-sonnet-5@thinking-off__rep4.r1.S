.globl lower_bound
.text
.type lower_bound,@function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
lower_bound:
    pushq   %r12
    pushq   %r13

    testq   %rdx, %rdx
    jle     .Ldone

    xorq    %r9, %r9        # t = 0

.Lloop_t:
    xorq    %r10, %r10      # lo = 0
    movq    %rdi, %r11      # hi = n
    movq    (%rcx,%r9,8), %rax  # key = keys[t]

.Lloop_bs:
    cmpq    %r11, %r10
    jge     .Lstore

    movq    %r11, %r12
    subq    %r10, %r12      # hi - lo
    sarq    $1, %r12        # (hi-lo)/2
    addq    %r10, %r12      # mid = lo + (hi-lo)/2

    movq    (%rsi,%r12,8), %r13  # sorted[mid]
    cmpq    %rax, %r13
    jl      .Lgo_right

    movq    %r12, %r11      # hi = mid
    jmp     .Lloop_bs

.Lgo_right:
    leaq    1(%r12), %r10   # lo = mid + 1
    jmp     .Lloop_bs

.Lstore:
    movq    %r10, (%r8,%r9,8)

    incq    %r9
    cmpq    %rdx, %r9
    jl      .Lloop_t

.Ldone:
    popq    %r13
    popq    %r12
    ret

.size lower_bound, .-lower_bound
