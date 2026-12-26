    .text
    .globl lower_bound
lower_bound:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14

    # Move arguments to callee-saved for safety
    movq %rdi, %rbp      # n
    movq %rsi, %rbx      # sorted
    movq %rdx, %r14      # q
    movq %rcx, %r12      # keys
    movq %r8,  %r13      # idx

    # If q <= 0, skip loop (though q >= 1)
    testq %r14, %r14
    jle .Lend

    xorl %r10d, %r10d    # t = 0

.Lloop_t:
    # Load current key: key = keys[t]
    movq (%r12,%r10,8), %rdi

    # Binary search: low in rax, high in rdx
    xorl %eax, %eax              # low = 0
    movq %rbp, %rdx              # high = n

.Lbinloop:
    cmpq %rdx, %rax              # if low >= high, done
    jge .Lfound

    # mid = (low + high) >> 1
    movq %rax, %rcx
    addq %rdx, %rcx
    shrq $1, %rcx

    # Compare sorted[mid] with key
    movq %rbx, %rsi
    leaq (%rsi,%rcx,8), %rsi    # rsi = &sorted[mid]
    cmpq %rdi, (%rsi)           # sorted[mid] - key
    jl .Lless                   # if sorted[mid] < key

    # sorted[mid] >= key, set high = mid
    movq %rcx, %rdx
    jmp .Lbinloop

.Lless:
    # sorted[mid] < key, set low = mid + 1
    incq %rcx
    movq %rcx, %rax
    jmp .Lbinloop

.Lfound:
    # Store result: idx[t] = low
    movq %rax, (%r13,%r10,8)

    incq %r10                   # t++
    cmpq %r14, %r10
    jl .Lloop_t

.Lend:
    # Restore callee-saved registers
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
