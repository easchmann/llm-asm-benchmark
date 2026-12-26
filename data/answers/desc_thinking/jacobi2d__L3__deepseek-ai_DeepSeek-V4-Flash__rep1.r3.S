    .text
    .globl jacobi2d
    .type jacobi2d, @function

/* 
   void jacobi2d(long tsteps, long n, double *A, double *B)
   - tsteps: number of iterations
   - n: matrix size (n x n)
   - A, B: row-major matrices, non-overlapping
*/

jacobi2d:
    # System V: rdi = tsteps, rsi = n, rdx = A, rcx = B
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments in callee-saved registers
    movq    %rdi, %r12          # r12 = tsteps
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %r14          # r14 = A
    movq    %rcx, %r15          # r15 = B

    # Compute stride = 8*n in rbx
    movq    %r13, %rbx
    shlq    $3, %rbx            # rbx = 8*n

    # Interior count = n-2 in r9
    movq    %r13, %r9
    subq    $2, %r9

    # Outer loop over tsteps
    movq    %r12, %rax
.Ltloop:
    testq   %rax, %rax
    jz      .Ldone
    decq    %rax

    # --- Phase 1: A -> B (interior only) ---
    movq    $1, %r11            # i = 1
.LrowAB:
    cmpq    %r9, %r11
    jg      .Lphase2

    # Compute base offset for row i: i*stride
    movq    %r11, %r10
    imulq   %rbx, %r10          # r10 = i*stride

    movq    $1, %r8             # j = 1
.LcolAB:
    cmpq    %r9, %r8
    jg      .LnextRowAB

    # Column offset = j*8
    movq    %r8, %rcx
    shlq    $3, %rcx            # rcx = j*8

    # Address of A[i][j] = A + i*stride + j*8
    leaq    (%r14,%r10), %rsi   # rsi = A + i*stride
    addq    %rcx, %rsi          # rsi = &A[i][j]

    # Address of B[i][j]
    leaq    (%r15,%r10), %rdi   # rdi = B + i*stride
    addq    %rcx, %rdi          # rdi = &B[i][j]

    # Load center
    movsd   (%rsi), %xmm0

    # Up: A[(i-1)*n + j] = A + (i-1)*stride + j*8
    leaq    -1(%r11), %rdx
    imulq   %rbx, %rdx
    addq    %rcx, %rdx
    movsd   (%r14,%rdx), %xmm1

    # Down: A[(i+1)*n + j] = A + (i+1)*stride + j*8
    leaq    1(%r11), %rdx
    imulq   %rbx, %rdx
    addq    %rcx, %rdx
    movsd   (%r14,%rdx), %xmm2

    # Left: A[i*n + (j-1)] = A + i*stride + (j-1)*8
    leaq    -1(%r8), %rdx
    shlq    $3, %rdx
    addq    %r10, %rdx
    movsd   (%r14,%rdx), %xmm3

    # Right: A[i*n + (j+1)] = A + i*stride + (j+1)*8
    leaq    1(%r8), %rdx
    shlq    $3, %rdx
    addq    %r10, %rdx
    movsd   (%r14,%rdx), %xmm4

    # Sum all five
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0

    # Multiply by 0.2
    mulsd   .Lc02(%rip), %xmm0

    # Store to B[i][j]
    movsd   %xmm0, (%rdi)

    incq    %r8
    jmp     .LcolAB

.LnextRowAB:
    incq    %r11
    jmp     .LrowAB

.Lphase2:
    # --- Phase 2: B -> A (interior only) ---
    movq    $1, %r11            # i = 1
.LrowBA:
    cmpq    %r9, %r11
    jg      .Ltloop

    # Compute base offset for row i
    movq    %r11, %r10
    imulq   %rbx, %r10

    movq    $1, %r8             # j = 1
.LcolBA:
    cmpq    %r9, %r8
    jg      .LnextRowBA

    # Column offset = j*8
    movq    %r8, %rcx
    shlq    $3, %rcx

    # Address of B[i][j]
    leaq    (%r15,%r10), %rsi
    addq    %rcx, %rsi

    # Address of A[i][j]
    leaq    (%r14,%r10), %rdi
    addq    %rcx, %rdi

    # Load center
    movsd   (%rsi), %xmm0

    # Up: B[(i-1)*n + j]
    leaq    -1(%r11), %rdx
    imulq   %rbx, %rdx
    addq    %rcx, %rdx
    movsd   (%r15,%rdx), %xmm1

    # Down: B[(i+1)*n + j]
    leaq    1(%r11), %rdx
    imulq   %rbx, %rdx
    addq    %rcx, %rdx
    movsd   (%r15,%rdx), %xmm2

    # Left: B[i*n + (j-1)]
    leaq    -1(%r8), %rdx
    shlq    $3, %rdx
    addq    %r10, %rdx
    movsd   (%r15,%rdx), %xmm3

    # Right: B[i*n + (j+1)]
    leaq    1(%r8), %rdx
    shlq    $3, %rdx
    addq    %r10, %rdx
    movsd   (%r15,%rdx), %xmm4

    # Sum
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0

    # Multiply by 0.2
    mulsd   .Lc02(%rip), %xmm0

    # Store to A[i][j]
    movsd   %xmm0, (%rdi)

    incq    %r8
    jmp     .LcolBA

.LnextRowBA:
    incq    %r11
    jmp     .LrowBA

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
.Lc02:
    .double 0.2

    .text
    .size jacobi2d, .-jacobi2d
