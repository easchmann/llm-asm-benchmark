# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# AT&T syntax, SysV x86-64 calling convention.

    .text
    .globl lower_bound
    .type lower_bound,@function

lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    testq   %rdx, %rdx
    jle     .Ldone

    pushq   %rbx
    pushq   %r12

    xorq    %r9, %r9          # t = 0

.Lloop_t:
    movq    (%rcx,%r9,8), %r10   # key = keys[t]
    xorq    %rax, %rax           # lo = 0
    movq    %rdi, %r11            # hi = n

.Lbsearch:
    cmpq    %r11, %rax
    jge     .Lstore
    movq    %r11, %rbx
    subq    %rax, %rbx           # hi - lo
    sarq    $1, %rbx             # (hi-lo)/2
    addq    %rax, %rbx           # mid = lo + (hi-lo)/2
    movq    (%rsi,%rbx,8), %r12  # sorted[mid]
    cmpq    %r10, %r12
    jl      .Llower
    movq    %rbx, %r11           # hi = mid
    jmp     .Lbsearch
.Llower:
    leaq    1(%rbx), %rax        # lo = mid + 1
    jmp     .Lbsearch

.Lstore:
    movq    %rax, (%r8,%r9,8)    # idx[t] = lo

    incq    %r9
    cmpq    %rdx, %r9
    jl      .Lloop_t

    popq    %r12
    popq    %rbx

.Ldone:
    ret

    .size lower_bound, .-lower_bound
