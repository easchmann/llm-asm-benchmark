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
    movq %rdi, %rbx    # n
    movq %rsi, %rbp    # sorted
    movq %rdx, %r12    # q
    movq %rcx, %r13    # keys
    movq %r8, %r14     # idx

    # Initialize loop counter t = 0
    xorq %r15, %r15

.loop_query:
    cmpq %r15, %r12
    jge .done

    # Load key = keys[t]
    movq (%r13,%r15,8), %rax

    # Binary search: lo = 0, hi = n
    xorq %r10, %r10
    movq %rbx, %r11

.binary_search:
    cmpq %r10, %r11
    jge .found

    # mid = (lo + hi) >> 1
    movq %r10, %rdx
    addq %r11, %rdx
    shrq $1, %rdx

    # Compare sorted[mid] with key
    movq (%rbp,%rdx,8), %rcx
    cmpq %rax, %rcx
    jl .less

    # sorted[mid] >= key: hi = mid
    movq %rdx, %r11
    jmp .binary_search

.less:
    # sorted[mid] < key: lo = mid + 1
    leaq 1(%rdx), %r10
    jmp .binary_search

.found:
    # Store result lo to idx[t]
    movq %r10, (%r14,%r15,8)

    # Increment t
    incq %r15
    jmp .loop_query

.done:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size lower_bound, .-lower_bound
