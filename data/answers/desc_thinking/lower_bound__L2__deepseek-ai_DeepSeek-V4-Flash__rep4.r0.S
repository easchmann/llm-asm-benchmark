    .text
    .globl lower_bound
    .type lower_bound, @function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8  = idx

lower_bound:
    # Save callee-saved registers we will use
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Use:
    # rbx = loop index t (0..q)
    # r12 = n
    # r13 = sorted pointer
    # r14 = keys pointer
    # r15 = idx pointer
    movq %rdi, %r12          # r12 = n
    movq %rsi, %r13          # r13 = sorted
    movq %rcx, %r14          # r14 = keys
    movq %r8,  %r15          # r15 = idx

    xorl %ebx, %ebx          # t = 0

.Lloop_keys:
    cmpq %rdx, %rbx          # t >= q?
    jge .Ldone

    movq (%r14,%rbx,8), %r8  # load key = keys[t]
    # Now binary search on sorted[0..n-1]
    xorl %esi, %esi          # lo = 0
    movq %r12, %rdi          # hi = n

.Lbsearch:
    cmpq %rsi, %rdi
    je .Lfound              # lo == hi, position = lo

    movq %rsi, %rax
    addq %rdi, %rax
    shrq $1, %rax           # mid = (lo+hi)/2   (unsigned, safe for n<2^63)

    cmpq (%r13,%rax,8), %r8  # sorted[mid] vs key
    jge .Lhigh              # if sorted[mid] >= key, search lower half
    leaq 1(%rax), %rsi      # else lo = mid+1
    jmp .Lbsearch

.Lhigh:
    movq %rax, %rdi         # hi = mid
    jmp .Lbsearch

.Lfound:
    movq %rsi, (%r15,%rbx,8) # idx[t] = lo

    incq %rbx               # t++
    jmp .Lloop_keys

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size lower_bound, .-lower_bound
