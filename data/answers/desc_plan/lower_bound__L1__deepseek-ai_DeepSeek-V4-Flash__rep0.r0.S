    .text
    .globl lower_bound

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
lower_bound:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdi, %r12          # n
    movq    %rsi, %r14          # sorted
    movq    %rdx, %r13          # q
    movq    %rcx, %rbx          # keys
    movq    %r8,  %r10          # idx

    xorl    %eax, %eax          # t = 0

.Louter:
    cmpq    %r13, %rax
    jge     .Lexit

    movq    (%rbx,%rax,8), %rcx # key

    # binary search
    xorl    %edi, %edi          # lo = 0
    movq    %r12, %rsi          # hi = n

.Lbin:
    cmpq    %rsi, %rdi
    jge     .Lstore

    # mid = (lo + hi) >> 1
    movq    %rdi, %rdx
    addq    %rsi, %rdx
    shrq    $1, %rdx

    movq    (%r14,%rdx,8), %r9  # sorted[mid]
    cmpq    %rcx, %r9
    jl      .Lgo_hi             # sorted[mid] < key -> lo = mid+1

    # else hi = mid
    movq    %rdx, %rsi
    jmp     .Lbin

.Lgo_hi:
    leaq    1(%rdx), %rdi
    jmp     .Lbin

.Lstore:
    movq    %rdi, (%r10,%rax,8)
    incq    %rax
    jmp     .Louter

.Lexit:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
