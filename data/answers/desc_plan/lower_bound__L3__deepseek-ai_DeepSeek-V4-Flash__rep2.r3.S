    .text
    .globl lower_bound
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx

lower_bound:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments in callee-saved registers
    movq    %rdi, %r15          # r15 = n (constant)
    movq    %rsi, %r14          # r14 = sorted base
    movq    %rcx, %rbx          # rbx = keys pointer (advances)
    movq    %r8,  %r12          # r12 = idx pointer (advances)
    movq    %rdx, %r13          # r13 = remaining key count (q)

    # Process each key one by one with scalar binary search
.Louter_loop:
    testq   %r13, %r13
    jz      .Ldone

    movq    (%rbx), %rax        # rax = key
    xorl    %r9d, %r9d          # lo = 0
    movq    %r15, %r10          # hi = n

.Lbinary_search:
    cmpq    %r9, %r10
    jle     .Lstore_result      # lo >= hi -> done

    movq    %r10, %r11
    subq    %r9, %r11
    shrq    $1, %r11
    addq    %r9, %r11           # mid = lo + (hi-lo)/2

    movq    (%r14,%r11,8), %rdi # load sorted[mid]
    cmpq    %rax, %rdi
    jge     .Lgo_hi             # sorted[mid] >= key -> hi = mid

    # sorted[mid] < key -> lo = mid + 1
    leaq    1(%r11), %r9
    jmp     .Lbinary_search

.Lgo_hi:
    movq    %r11, %r10
    jmp     .Lbinary_search

.Lstore_result:
    movq    %r9, (%r12)         # idx[i] = lo
    addq    $8, %rbx
    addq    $8, %r12
    decq    %r13
    jmp     .Louter_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
