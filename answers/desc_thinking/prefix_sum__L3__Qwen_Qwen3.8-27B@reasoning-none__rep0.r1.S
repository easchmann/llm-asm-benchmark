    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # void prefix_sum(long n, const long *a, long *out)
    # rdi = n
    # rsi = a
    # rdx = out

    # Save registers we will clobber
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # r12 = n
    mov    %rdi, %r12
    # r13 = a
    mov    %rsi, %r13
    # r14 = out
    mov    %rdx, %r14

    # Check if n <= 0
    cmp    $0, %r12
    jle    .Ldone

    # Initialize
    mov    $0, %r15          # i = 0
    mov    $0, %rbx          # running_sum = 0

.Lloop:
    # Load a[i]
    mov    (%r13,%r15,8), %rax
    # Add to running sum
    add    %rax, %rbx
    # Store to out[i]
    mov    %rbx, (%r14,%r15,8)
    # Increment i
    inc    %r15
    # Check if done
    cmp    %r12, %r15
    jl     .Lloop

.Ldone:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size prefix_sum, .-prefix_sum
