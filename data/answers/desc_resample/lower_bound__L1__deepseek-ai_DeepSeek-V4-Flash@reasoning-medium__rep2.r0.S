.text
.globl lower_bound

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# System V AMD64 calling convention
# rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx

lower_bound:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12          # n
    movq %rsi, %r13          # sorted
    movq %rdx, %r14          # q
    movq %rcx, %r15          # keys
    movq %r8, %rbx           # idx

    xorl %r8d, %r8d          # i = 0

.Lloop:
    cmpq %r14, %r8           # i < q ?
    jge .Ldone

    movq 0(%r15,%r8,8), %rcx # key = keys[i]

    # binary search for lower bound
    xorl %edx, %edx          # low = 0
    movq %r12, %rdi          # high = n

.Lbs:
    cmpq %rdi, %rdx          # low < high ?
    jge .Lfound

    movq %rdi, %rax
    subq %rdx, %rax          # high - low
    shrq $1, %rax            # (high - low) / 2
    addq %rdx, %rax          # mid = low + (high - low) / 2

    movq 0(%r13,%rax,8), %r9 # sorted[mid]
    cmpq %rcx, %r9          # sorted[mid] < key ?
    jl .Lless

    # sorted[mid] >= key  ->  high = mid
    movq %rax, %rdi
    jmp .Lbs

.Lless:
    leaq 1(%rax), %rdx      # low = mid + 1
    jmp .Lbs

.Lfound:
    movq %rdx, 0(%rbx,%r8,8) # idx[i] = low
    incq %r8
    jmp .Lloop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
