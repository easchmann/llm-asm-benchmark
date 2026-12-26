.text
.globl lower_bound
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
lower_bound:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # save arguments in callee-saved registers
    movq %rdi, %rbx          # n
    movq %rsi, %r13          # sorted
    movq %rdx, %r12          # q
    movq %rcx, %r14          # keys
    movq %r8,  %r15          # idx

    xorl %ecx, %ecx          # t = 0
.Lquery_loop:
    cmpq %r12, %rcx          # if t >= q, exit
    jge .Ldone

    # key = keys[t]
    movq (%r14,%rcx,8), %rdx

    # binary search: low = rsi (0), high = rdi (n)
    xorl %esi, %esi          # low = 0
    movq %rbx, %rdi          # high = n

.Lbin_loop:
    cmpq %rsi, %rdi          # while low < high
    jle .Lbin_end

    # mid = low + (high - low) / 2
    movq %rdi, %rax
    subq %rsi, %rax          # rax = high - low
    shrq $1, %rax            # rax = (high - low) / 2
    addq %rsi, %rax          # rax = mid

    # compare sorted[mid] with key
    movq (%r13,%rax,8), %r10
    cmpq %rdx, %r10
    jge .Lset_high           # if sorted[mid] >= key, high = mid

    # sorted[mid] < key → low = mid + 1
    incq %rax
    movq %rax, %rsi
    jmp .Lbin_loop

.Lset_high:
    movq %rax, %rdi          # high = mid
    jmp .Lbin_loop

.Lbin_end:
    # answer is low (in rsi)
    movq %rsi, (%r15,%rcx,8)
    incq %rcx
    jmp .Lquery_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
