.text
.globl lower_bound
.type lower_bound, @function

lower_bound:
    # Save callee-saved registers
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Move arguments to callee-saved registers
    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = sorted
    movq    %rdx, %r14      # r14 = q
    movq    %rcx, %r15      # r15 = keys
    movq    %r8,  %rbx      # rbx = idx

    xorl    %ebp, %ebp      # i = 0

.Lloop:
    cmpq    %r14, %rbp      # if i >= q, done
    jge     .Lend

    # key = keys[i]
    movq    (%r15, %rbp, 8), %rdi

    # binary search: lo = rax, hi = rdx
    xorl    %eax, %eax      # lo = 0
    movq    %r12, %rdx      # hi = n

.Lsearch:
    cmpq    %rdx, %rax      # if lo >= hi, exit
    jge     .Lfound

    leaq    (%rax, %rdx), %rcx
    shrq    %rcx            # mid = (lo + hi) / 2

    # if sorted[mid] >= key, hi = mid, else lo = mid + 1
    cmpq    %rdi, (%r13, %rcx, 8)   # compare sorted[mid] - key
    jge     .Lelse

    leaq    1(%rcx), %rax   # lo = mid + 1
    jmp     .Lsearch

.Lelse:
    movq    %rcx, %rdx      # hi = mid
    jmp     .Lsearch

.Lfound:
    # idx[i] = lo
    movq    %rax, (%rbx, %rbp, 8)

    incq    %rbp
    jmp     .Lloop

.Lend:
    # Restore callee-saved registers
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    retq

.size lower_bound, .-lower_bound
