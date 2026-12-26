.section .text
.globl lower_bound
.type lower_bound, @function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
# For each key, find lower_bound index in sorted array and store to idx.

lower_bound:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee-saved registers for duration of function
    movq %rdi, %rbx        # n
    movq %rsi, %r12        # sorted
    movq %rdx, %r13        # q
    movq %rcx, %r14        # keys
    movq %r8,  %r15        # idx

    xorl %ebp, %ebp        # i = 0

.Lloop_outer:
    cmpq %r13, %rbp        # i - q
    jge .Ldone             # if i >= q, exit

    # Load key = keys[i]
    movq (%r14,%rbp,8), %rax   # rax = key

    # Binary search for lower bound
    xorl %esi, %esi        # lo = 0
    movq %rbx, %rdi        # hi = n

.Lwhile:
    cmpq %rsi, %rdi        # hi - lo
    jle .Lendwhile         # if hi <= lo, exit loop

    leaq (%rsi,%rdi), %rdx # rdx = lo + hi
    shrq $1, %rdx          # rdx = mid = (lo+hi)/2

    # Compare sorted[mid] with key
    movq (%r12,%rdx,8), %rcx   # rcx = sorted[mid]
    cmpq %rax, %rcx            # sorted[mid] - key
    jge .Lmid_ge               # if sorted[mid] >= key, go left

    # sorted[mid] < key -> lo = mid + 1
    leaq 1(%rdx), %rsi
    jmp .Lwhile

.Lmid_ge:
    # sorted[mid] >= key -> hi = mid
    movq %rdx, %rdi
    jmp .Lwhile

.Lendwhile:
    # result is lo (in rsi)
    movq %rsi, (%r15,%rbp,8)   # idx[i] = lo

    incq %rbp                 # i++
    jmp .Lloop_outer

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp

    ret
.size lower_bound, .-lower_bound
