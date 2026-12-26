.text
.globl jacobi1d
.type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# System V ABI:
#   %rdi = tsteps
#   %rsi = n
#   %rdx = A
#   %rcx = B

jacobi1d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r12

    # Save arguments
    movq    %rdi, %r15      # tsteps
    movq    %rsi, %r14      # n
    movq    %rdx, %r13      # A
    movq    %rcx, %r12      # B

    # 3.0 as double
    movabsq $0x4008000000000000, %rax
    movq    %rax, %xmm3      # xmm3 = 3.0

    # n-1
    leaq    -1(%r14), %rbx   # %rbx = n-1

    .Louter_loop:
        testq   %r15, %r15
        je      .Ldone

        # Step 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 for i=1..n-2
        movq    $1, %r12
        movq    $1, %rcx
        .Lstep1_loop:
            cmpq    %rbx, %r12
            jge     .Lstep1_done

            # rax = i * 8
            movq    %r12, %rax
            shll    $3, %eax  # rax = i * 8

            # Load A[i-1], A[i], A[i+1]
            movsd   -8(%r13,%rax), %xmm0   # A[i-1]
            movsd   (%r13,%rax), %xmm1     # A[i]
            movsd   8(%r13,%rax), %xmm2    # A[i+1]

            addsd   %xmm1, %xmm0            # A[i-1] + A[i]
            addsd   %xmm2, %xmm0            # A[i-1] + A[i] + A[i+1]
            divsd   %xmm3, %xmm0            # / 3.0

            movsd   %xmm0, (%r12,%rax)      # B[i]

            incq    %r12
            jmp     .Lstep1_loop
        .Lstep1_done:

        # Step 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 for i=1..n-2
        movq    $1, %r12
        .Lstep2_loop:
            cmpq    %rbx, %r12
            jge     .Lstep2_done

            # rax = i * 8
            movq    %r12, %rax
            shll    $3, %eax  # rax = i * 8

            # Load B[i-1], B[i], B[i+1]
            movsd   -8(%r12,%rax), %xmm0    # B[i-1]
            movsd   (%r12,%rax), %xmm1      # B[i]
            movsd   8(%r12,%rax), %xmm2     # B[i+1]

            addsd   %xmm1, %xmm0
            addsd   %xmm2, %xmm0
            divsd   %xmm3, %xmm0

            movsd   %xmm0, (%r13,%rax)      # A[i]

            incq    %r12
            jmp     .Lstep2_loop
        .Lstep2_done:

        decq    %r15
        jmp     .Louter_loop
    .Ldone:

    # Restore B pointer to %rcx? No, we just return
    popq    %r12
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size jacobi1d, .-jacobi1d
