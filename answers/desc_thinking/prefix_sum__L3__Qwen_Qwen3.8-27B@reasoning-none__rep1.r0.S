# void prefix_sum(long n, const long *a, long *out)
# System V ABI: 
#   %rdi = n
#   %rsi = a
#   %rdx = out

    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # Save callee-saved registers we will use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # %rdi = n
    # %rsi = a
    # %rdx = out

    # We'll process elements in a loop.
    # Use a scalar approach for simplicity and correctness.
    # For each i from 0 to n-1:
    #   sum += a[i]
    #   out[i] = sum

    movq %rdi, %r11        # r11 = n
    movq %rsi, %r12        # r12 = a
    movq %rdx, %r13        # r13 = out
    movq $0, %r14          # r14 = running sum
    movq $0, %r15          # r15 = index i

.prefix_sum_loop:
    # Load a[i]
    movq (%r12, %r15, 8), %rax
    # sum += a[i]
    addq %rax, %r14
    # out[i] = sum
    movq %r14, (%r13, %r15, 8)
    # i++
    incq %r15
    # loop if i < n
    cmpq %r11, %r15
    jl .prefix_sum_loop

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx

    ret

    .size prefix_sum, .-prefix_sum
