.section .text
.global lower_bound
.type lower_bound, @function
lower_bound:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee-saved registers
    movq %rdi, %rbx      # n
    movq %rsi, %r12      # sorted
    movq %rdx, %rbp      # q
    movq %rcx, %r13      # keys
    movq %r8,  %r14      # idx

    xorq %r15, %r15      # t = 0

outer_loop:
    cmpq %r15, %rbp
    jge done

    # Load current key: keys[t]
    movq (%r13,%r15,8), %rax

    # Binary search initialization
    xorq %rcx, %rcx          # lo = 0
    movq %rbx, %rdx          # hi = n

inner_loop:
    cmpq %rcx, %rdx
    jge inner_done           # exit if lo >= hi

    # mid = lo + (hi - lo) / 2
    movq %rdx, %rsi
    subq %rcx, %rsi
    shrq $1, %rsi
    addq %rcx, %rsi          # mid in rsi

    # Compare sorted[mid] with key
    movq (%r12,%rsi,8), %rdi
    cmpq %rax, %rdi          # signed comparison: sorted[mid] - key

    # Branchless update of lo/hi
    leaq 1(%rsi), %rdi       # mid + 1
    cmovl %rdi, %rcx         # if sorted[mid] < key, lo = mid + 1
    cmovge %rsi, %rdx        # else hi = mid

    jmp inner_loop

inner_done:
    # Store result: idx[t] = lo
    movq %rcx, (%r14,%r15,8)

    incq %r15
    jmp outer_loop

done:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size lower_bound, .-lower_bound
