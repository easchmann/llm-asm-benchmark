.section .text
.globl lower_bound

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#   rdi = n
#   rsi = sorted
#   rdx = q
#   rcx = keys
#   r8  = idx

lower_bound:
    # Save callee-saved registers we intend to use
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r11          # r11 = n
    movq    %rsi, %rbp          # rbp = sorted
    movq    %rdx, %r12          # r12 = q
    movq    %rcx, %r13          # r13 = keys
    movq    %r8,  %r14          # r14 = idx

    xorl    %r15d, %r15d        # t = 0

.Louter_loop:
    cmpq    %r12, %r15          # if t >= q, done
    jge     .Ldone

    # Load current key: keys[t]
    movq    (%r13,%r15,8), %r8

    # Initialize binary search
    xorl    %r10d, %r10d        # lo = 0
    movq    %r11, %r9           # hi = n

.Lbinary_search:
    cmpq    %r10, %r9           # if hi <= lo, exit search
    jle     .Lsearch_done

    # mid = lo + (hi - lo) / 2
    movq    %r9, %rax
    subq    %r10, %rax
    shrq    $1, %rax
    addq    %r10, %rax

    # Compare sorted[mid] with key
    movq    (%rbp,%rax,8), %rcx # rcx = sorted[mid]
    cmpq    %r8, %rcx           # flags from sorted[mid] - key
    jl      .Lless              # if sorted[mid] < key

    # else: hi = mid
    movq    %rax, %r9
    jmp     .Lbinary_search

.Lless:
    # lo = mid + 1
    leaq    1(%rax), %r10
    jmp     .Lbinary_search

.Lsearch_done:
    # idx[t] = lo
    movq    %r10, (%r14,%r15,8)

    incq    %r15
    jmp     .Louter_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret
