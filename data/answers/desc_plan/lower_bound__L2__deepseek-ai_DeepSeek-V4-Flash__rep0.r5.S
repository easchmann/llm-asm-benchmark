    .text
    .globl lower_bound

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

lower_bound:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments
    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = sorted
    movq    %rdx, %r14          # r14 = q
    movq    %rcx, %r15          # r15 = keys
    movq    %r8, %rbp           # rbp = idx

    # rbx = t (key index)
    xorl    %ebx, %ebx

.Louter_loop:
    cmpq    %r14, %rbx          # t < q ?
    jge     .Ldone

    # Binary search for keys[rbx]
    # low = 0, high = n
    xorl    %eax, %eax          # r8 = low = 0
    movq    %r12, %rdx          # r9 = high = n

.Lsearch_loop:
    cmpq    %rax, %rdx          # low < high ?
    jle     .Lfound

    # mid = (low + high) >> 1
    movq    %rax, %rcx
    addq    %rdx, %rcx
    shrq    $1, %rcx            # rcx = mid

    # load sorted[mid]
    movq    (%r13,%rcx,8), %rsi
    # load key
    movq    (%r15,%rbx,8), %rdi

    # if sorted[mid] >= key, high = mid, else low = mid+1
    cmpq    %rdi, %rsi
    jge     .Lset_high
    leaq    1(%rcx), %rax       # low = mid+1
    jmp     .Lsearch_loop
.Lset_high:
    movq    %rcx, %rdx          # high = mid
    jmp     .Lsearch_loop

.Lfound:
    # store result
    movq    %rax, (%rbp,%rbx,8)

    # next key
    incq    %rbx
    jmp     .Louter_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.section .note.GNU-stack,"",@progbits
