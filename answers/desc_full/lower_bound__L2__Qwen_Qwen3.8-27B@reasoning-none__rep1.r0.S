    .globl lower_bound
    .text
    .type lower_bound, @function

lower_bound:
    # void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
    # System V x86-64: rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx
    # Callee-saved: rbx, rbp, r12-r15, rsp

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = sorted
    movq    %rdx, %r14      # r14 = q
    movq    %rcx, %r15      # r15 = keys
    movq    %r8, %rbx       # rbx = idx

    testq   %r14, %r14
    jz      .Lend

    xorl    %edi, %edi      # edi = t = 0 (using rdi as loop counter, caller-saved)
.Louter:
    movq    (%r15, %rdi, 8), %r11   # r11 = keys[t]

    xorq    %r10, %r10      # r10 = low = 0
    movq    %r12, %r9       # r9 = high = n

    .Linner:
    cmpq    %r9, %r10
    jge     .Linner_done

    movq    %r9, %r8
    subq    %r10, %r8       # r8 = high - low
    sarq    $1, %r8
    addq    %r10, %r8       # r8 = mid

    movq    (%r13, %r8, 8), %rax   # rax = sorted[mid]

    cmpq    %r11, %rax
    jl      .Linner_right

    movq    %r8, %r9        # high = mid
    jmp     .Linner

    .Linner_right:
    addq    $1, %r8
    movq    %r8, %r10       # low = mid + 1
    jmp     .Linner

    .Linner_done:
    movq    %r10, (%rbx, %rdi, 8)  # idx[t] = r10

    incq    %rdi
    cmpq    %r14, %rdi
    jl      .Louter

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size lower_bound, .-lower_bound
