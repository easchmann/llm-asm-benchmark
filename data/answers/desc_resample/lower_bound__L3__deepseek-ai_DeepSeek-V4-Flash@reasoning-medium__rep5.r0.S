    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = sorted
    movq    %rdx, %r14          # r14 = q
    movq    %rcx, %r15          # r15 = keys
    movq    %r8,  %rbx          # rbx = idx

    xorl    %eax, %eax          # i = 0

.Louter:
    cmpq    %r14, %rax          # if i >= q -> done
    jge     .Ldone

    movq    (%r15,%rax,8), %rcx # key = keys[i]

    xorl    %esi, %esi          # low = 0
    movq    %r12, %rdx          # high = n

.Lbinloop:
    cmpq    %rdx, %rsi          # while low < high
    jge     .Loutbin

    leaq    (%rsi,%rdx), %rdi   # mid = (low + high) / 2
    shrq    $1, %rdi

    movq    (%r13,%rdi,8), %r8  # sorted[mid]
    cmpq    %rcx, %r8
    jl      .Llow

    movq    %rdi, %rdx          # high = mid
    jmp     .Lbinloop

.Llow:
    leaq    1(%rdi), %rsi       # low = mid + 1
    jmp     .Lbinloop

.Loutbin:
    movq    %rsi, (%rbx,%rax,8) # idx[i] = low

    incq    %rax
    jmp     .Louter

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size lower_bound, .-lower_bound
