    .text
    .globl jacobi1d
    .type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# Arguments:
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B

jacobi1d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp            # align stack

    # r9 = n-2 (number of interior elements)
    leaq    -2(%rsi), %r9

    # We'll process up to 4 interior elements at a time with AVX2
    # Compute interior start indices: A+1, B+1
    leaq    8(%rdx), %r10       # r10 = &A[1]
    leaq    8(%rcx), %r11       # r11 = &B[1]

    # Main loop over tsteps
    xorl    %r12d, %r12d        # outer loop counter
.Ltstep_loop:
    cmpq    %rdi, %r12
    jge     .Ldone

    # Step 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3, for i=1..n-2
    # Use AVX2 for 4 elements at a time
    movq    %r9, %r13           # r13 = interior count
    movq    %r10, %r14          # r14 = &A[1]
    movq    %r11, %r15          # r15 = &B[1]

    # Process 4 elements at a time
    xorl    %eax, %eax          # inner loop index
.Linner_b4:
    cmpq    %r9, %rax
    jge     .Linner_b_done
    addq    $4, %rax
    cmpq    %r9, %rax
    jg      .Linner_b_remaining

    # Load A[i-1], A[i], A[i+1] for 4 elements
    vmovupd -8(%r14,%rax,8), %ymm0   # A[i-1..i+2] -> actually i-1..i+2? We need 6 elements! 
    # Better use scalar loads or load 4-element chunks carefully.

    # Let's do it differently: process 2 elements at a time using SSE2 for simplicity
    # or just use scalar loop (simpler and correct)

    # Alternative: scalar loop (correct for all sizes)
    # We'll use scalar for now to ensure correctness.

    # Process B update scalar
    xorl    %eax, %eax
.Linner_b:
    cmpq    %r9, %rax
    jge     .Linner_b_done
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    movsd   (%r14,%rax,8), %xmm0    # A[i]
    addsd   -8(%r14,%rax,8), %xmm0  # +A[i-1]
    addsd   8(%r14,%rax,8), %xmm0   # +A[i+1]
    divsd   .L3, %xmm0              # /3
    movsd   %xmm0, (%r15,%rax,8)    # B[i]
    incq    %rax
    jmp     .Linner_b
.Linner_b_done:

    # Step 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3, for i=1..n-2
    movq    %r9, %r13
    movq    %r11, %r14          # r14 = &B[1]
    movq    %r10, %r15          # r15 = &A[1]
    xorl    %eax, %eax
.Linner_a:
    cmpq    %r9, %rax
    jge     .Linner_a_done
    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    movsd   (%r14,%rax,8), %xmm0    # B[i]
    addsd   -8(%r14,%rax,8), %xmm0  # +B[i-1]
    addsd   8(%r14,%rax,8), %xmm0   # +B[i+1]
    divsd   .L3, %xmm0              # /3
    movsd   %xmm0, (%r15,%rax,8)    # A[i]
    incq    %rax
    jmp     .Linner_a
.Linner_a_done:

    incq    %r12
    jmp     .Ltstep_loop
.Ldone:

    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
.L3:
    .double 3.0

    .size   jacobi1d, .-jacobi1d
    .section .note.GNU-stack,"",@progbits
