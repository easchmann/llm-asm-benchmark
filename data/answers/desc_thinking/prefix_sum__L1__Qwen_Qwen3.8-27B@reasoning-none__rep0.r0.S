# void prefix_sum(long n, const long *a, long *out)
# System V ABI: rdi = n, rsi = a, rdx = out

    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %rax

    # rdi = n, rsi = a, rdx = out
    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # a
    movq    %rdx, %r14          # out

    # Initialize running sum to 0
    xorq    %rbx, %rbx          # s = 0

    # Simple sequential loop
    # We could unroll, but let's keep it simple and correct.
    # Actually, let's do a basic loop for clarity and correctness.

    xorq    %rax, %rax          # i = 0

.Lloop:
    # Load a[i]
    movq    (%r13,%rax,8), %r15   # r15 = a[i]
    # s += a[i]
    addq    %r15, %rbx            # s = s + a[i]
    # out[i] = s
    movq    %rbx, (%r14,%rax,8)   # out[i] = s

    # i++
    incq    %rax
    # Check if i < n
    cmpq    %r12, %rax
    jl      .Lloop

    popq    %rax
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size prefix_sum, .-prefix_sum
