.globl prefix_sum
prefix_sum:
    # System V: rdi = n, rsi = a, rdx = out
    # Preserve callee-saved registers we use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    # Save arguments
    movq %rdi, %r12          # n
    movq %rsi, %r13          # a
    movq %rdx, %r14          # out

    # Initialize running sum
    xorq %rbx, %rbx          # sum = 0

    # Loop counter
    xorq %rcx, %rcx          # i = 0

.Lloop:
    cmpq %r12, %rcx          # i < n ?
    jge .Ldone

    # Load a[i]
    movq (%r13,%rcx,8), %rax # rax = a[i]
    addq %rax, %rbx          # sum += a[i]
    movq %rbx, (%r14,%rcx,8) # out[i] = sum

    incq %rcx                # i++
    jmp .Lloop

.Ldone:
    # Restore callee-saved registers
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
