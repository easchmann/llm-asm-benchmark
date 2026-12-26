.globl lower_bound
.text

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

lower_bound:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Keep args in callee-saved registers
    movq %rdi, %r12          # n
    movq %rsi, %r13          # sorted
    movq %rdx, %r14          # q
    movq %rcx, %r15          # keys
    movq %r8, %rbx           # idx

    xorl %ebp, %ebp          # t = 0

loop_t:
    cmpq %r14, %rbp
    jge done

    # Load key[t]
    movq (%r15,%rbp,8), %rdi

    # Binary search in sorted[0..n-1]
    xorl %eax, %eax          # low = 0
    movq %r12, %rsi          # high = n

binary_loop:
    cmpq %rsi, %rax
    jge found_low

    # mid = low + (high - low) / 2
    movq %rsi, %rdx
    subq %rax, %rdx          # high - low
    shrq %rdx                # /2 (logical shift for non-negative)
    addq %rax, %rdx          # low + half = mid

    # Compare sorted[mid] with key
    movq (%r13,%rdx,8), %rcx
    cmpq %rdi, %rcx
    jl  move_low             # if sorted[mid] < key, low = mid+1

    # else high = mid
    movq %rdx, %rsi
    jmp binary_loop

move_low:
    incq %rax
    jmp binary_loop

found_low:
    # Store result idx[t] = low
    movq %rax, (%rbx,%rbp,8)

    incq %rbp
    jmp loop_t

done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
