.globl lower_bound

.text

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)

lower_bound:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    movq %rdi, %r14          # n
    movq %rsi, %r15          # sorted
    movq %rdx, %r13          # q
    movq %rcx, %r12          # keys
    movq %r8, %rbx           # idx

    xorl %ebp, %ebp          # t = 0

.Lloop_t:
    cmpq %r13, %rbp
    jge .Ldone

    movq (%r12,%rbp,8), %rdx # key = keys[t]
    xorl %ecx, %ecx          # low = 0
    movq %r14, %rax          # high = n

.Lbinloop:
    cmpq %rax, %rcx
    jge .Lfound              # low >= high, done

    movq %rax, %rsi
    subq %rcx, %rsi
    shrq %rsi
    addq %rcx, %rsi          # mid = low + (high - low) / 2

    movq (%r15,%rsi,8), %rdi # sorted[mid]
    cmpq %rdx, %rdi
    jl .Lright_move          # if sorted[mid] < key, move right

    # else: sorted[mid] >= key, move left
    movq %rsi, %rax          # high = mid
    jmp .Lbinloop

.Lright_move:
    leaq 1(%rsi), %rcx       # low = mid + 1
    jmp .Lbinloop

.Lfound:
    movq %rcx, (%rbx,%rbp,8) # idx[t] = low
    incq %rbp
    jmp .Lloop_t

.Ldone:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
