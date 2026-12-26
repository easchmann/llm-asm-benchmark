    .text
    .globl jacobi1d
    .type jacobi1d, @function

jacobi1d:
    # Arguments:
    # %rdi = tsteps
    # %rsi = n
    # %rdx = A
    # %rcx = B

    # System V calling convention:
    # Callee-saved registers must be preserved:
    # rbx, r12, r13, r14, r15, rbp, rsp
    # We need to save and restore any of these we modify.

    # Arguments:
    # %rdi = tsteps
    # %rsi = n
    # %rdx = A
    # %rcx = B

    # Save callee-saved registers we'll use: rbx, r12
    # Actually, let's use r12 and r13 for our loop variables instead,
    # and preserve rbx and r12.

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Set up our registers
    movq    %rdi, %r14      # tsteps
    movq    %rsi, %r15      # n
    movq    %rdx, %rbx      # A
    movq    %rcx, %r12      # B
    movq    %rsi, %r13      # will use r13 for loop counter

    # If n < 3, return immediately. But problem says n >= 3.
    cmpq    $3, %r15
    jb      .Lcleanup

    # count = n - 2
    subq    $2, %r15        # r15 = n - 2 (number of interior points)

    # Load 1/3.0 into xmm3
    movsd   .LC0, %xmm3

.Louter:
    # Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i = 1..n-2
    # We'll iterate i from 1 to n-2

    movq    $1, %r13        # i = 1
    movq    %r15, %rax      # rax = count = n-2

.Lpass1_inner:
    # Compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    # A[i-1] is at A + (i-1)*8
    # A[i]   is at A + i*8
    # A[i+1] is at A + (i+1)*8

    movq    %r13, %rax
    decq    %rax            # rax = i - 1
    leaq    0(,%rax,8), %rax  # rax = (i-1)*8
    addq    %rbx, %rax      # rax = &A[i-1]
    movsd   (%rax), %xmm0   # xmm0 = A[i-1]

    movq    %r13, %rax
    leaq    0(,%rax,8), %rax  # rax = i*8
    addq    %rbx, %rax      # rax = &A[i]
    movsd   (%rax), %xmm1   # xmm1 = A[i]

    movq    %r13, %rax
    incq    %rax            # rax = i + 1
    leaq    0(,%rax,8), %rax  # rax = (i+1)*8
    addq    %rbx, %rax      # rax = &A[i+1]
    movsd   (%rax), %xmm2   # xmm2 = A[i+1]

    addsd   %xmm1, %xmm0    # xmm0 = A[i-1] + A[i]
    addsd   %xmm2, %xmm0    # xmm0 = A[i-1] + A[i] + A[i+1]

    # Divide by 3: multiply by (1/3)
    mulsd   %xmm3, %xmm0    # xmm0 = (A[i-1] + A[i] + A[i+1]) / 3

    # Store to B[i]
    movq    %r13, %rax
    leaq    0(,%rax,8), %rax  # rax = i*8
    addq    %r12, %rax      # rax = &B[i]
    movsd   %xmm0, (%rax)

    incq    %r13            # i++
    decq    %rax            # count--
    jne     .Lpass1_inner

    # Pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i = 1..n-2
    movq    $1, %r13        # i = 1
    movq    %r15, %rax      # rax = count = n-2

.Lpass2_inner:
    # Compute A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    # B[i-1] is at B + (i-1)*8
    # B[i]   is at B + i*8
    # B[i+1] is at B + (i+1)*8

    movq    %r13, %rax
    decq    %rax            # rax = i - 1
    leaq    0(,%rax,8), %rax  # rax = (i-1)*8
    addq    %r12, %rax      # rax = &B[i-1]
    movsd   (%rax), %xmm0   # xmm0 = B[i-1]

    movq    %r13, %rax
    leaq    0(,%rax,8), %rax  # rax = i*8
    addq    %r12, %rax      # rax = &B[i]
    movsd   (%rax), %xmm1   # xmm1 = B[i]

    movq    %r13, %rax
    incq    %rax            # rax = i + 1
    leaq    0(,%rax,8), %rax  # rax = (i+1)*8
    addq    %r12, %rax      # rax = &B[i+1]
    movsd   (%rax), %xmm2   # xmm2 = B[i+1]

    addsd   %xmm1, %xmm0    # xmm0 = B[i-1] + B[i]
    addsd   %xmm2, %xmm0    # xmm0 = B[i-1] + B[i] + B[i+1]

    mulsd   %xmm3, %xmm0    # xmm0 = (B[i-1] + B[i] + B[i+1]) / 3

    # Store to A[i]
    movq    %r13, %rax
    leaq    0(,%rax,8), %rax  # rax = i*8
    addq    %rbx, %rax      # rax = &A[i]
    movsd   %xmm0, (%rax)

    incq    %r13            # i++
    decq    %rax            # count--
    jne     .Lpass2_inner

    decq    %r14            # tsteps--
    jne     .Louter

.Lcleanup:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
.LC0:
    .quad   0x3FD5555555555555  # 1.0/3.0 = 0.3333...

    .section .note.GNU-stack,"",@progbits
