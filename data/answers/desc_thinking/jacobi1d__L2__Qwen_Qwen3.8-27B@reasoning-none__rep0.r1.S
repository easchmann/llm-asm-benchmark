    .text
    .globl jacobi1d
    .type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# System V calling convention:
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B

jacobi1d:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11

    # Save arguments to callee-saved registers
    movq    %rdi, %r15      # tsteps
    movq    %rsi, %r14      # n
    movq    %rdx, %r13      # A
    movq    %rcx, %r12      # B

    # m = n - 2 (number of interior points)
    movq    %r14, %rbx
    subq    $2, %rbx        # rbx = m

    # If m <= 0, do nothing (n >= 3 per spec, but be safe)
    cmpq    $0, %rbx
    jle     .Ldone

    # Precompute 1/3.0 as a constant
    # 1/3.0 in double = 0x3FD5555555555555
    movabs  $0x3FD5555555555555, %rax
    movq    %rax, %xmm0

    # Outer loop: iterate tsteps times
.Louter:
    # Phase 1: B[i+1] = (A[i] + A[i+1] + A[i+2]) / 3.0 for i = 0..m-1
    #
    # Pointers:
    #   r8  -> A[i]     (starts at A[0])
    #   r9  -> A[i+1]   (starts at A[1])
    #   r10 -> A[i+2]   (starts at A[2])
    #   rax -> B[i+1]   (starts at B[1])
    #   r11 = m         (loop counter)

    movq    %rbx, %r11          # r11 = m
    leaq    (%r13), %r8         # r8 = A + 0
    leaq    8(%r13), %r9        # r9 = A + 8 (i.e., A[1])
    leaq    16(%r13), %r10      # r10 = A + 16 (i.e., A[2])
    leaq    8(%r12), %rax       # rax = B + 8 (i.e., B[1])

.Lphase1:
    # Load A[i], A[i+1], A[i+2]
    movsd   (%r8), %xmm1
    movsd   (%r9), %xmm2
    movsd   (%r10), %xmm3

    # sum = A[i] + A[i+1] + A[i+2]
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1

    # B[i+1] = sum * (1/3)
    mulsd   %xmm0, %xmm1

    # Store
    movsd   %xmm1, (%rax)

    # Advance pointers
    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %r10
    addq    $8, %rax

    decq    %r11
    jnz     .Lphase1

    # Phase 2: A[i+1] = (B[i] + B[i+1] + B[i+2]) / 3.0 for i = 0..m-1
    #
    # Pointers:
    #   r8  -> B[i]     (starts at B[0])
    #   r9  -> B[i+1]   (starts at B[1])
    #   r10 -> B[i+2]   (starts at B[2])
    #   rax -> A[i+1]   (starts at A[1])
    #   r11 = m         (loop counter)

    movq    %rbx, %r11          # r11 = m
    leaq    (%r12), %r8         # r8 = B + 0
    leaq    8(%r12), %r9        # r9 = B + 8 (i.e., B[1])
    leaq    16(%r12), %r10      # r10 = B + 16 (i.e., B[2])
    leaq    8(%r13), %rax       # rax = A + 8 (i.e., A[1])

.Lphase2:
    # Load B[i], B[i+1], B[i+2]
    movsd   (%r8), %xmm1
    movsd   (%r9), %xmm2
    movsd   (%r10), %xmm3

    # sum = B[i] + B[i+1] + B[i+2]
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1

    # A[i+1] = sum * (1/3)
    mulsd   %xmm0, %xmm1

    # Store
    movsd   %xmm1, (%rax)

    # Advance pointers
    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %r10
    addq    $8, %rax

    decq    %r11
    jnz     .Lphase2

    # Decrement tsteps and loop
    decq    %r15
    jnz     .Louter

.Ldone:
    # Restore callee-saved registers
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size jacobi1d, .-jacobi1d
    .section .note.GNU-stack,"",@progbits
