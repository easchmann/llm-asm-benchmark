    .text
    .globl jacobi1d
    .type jacobi1d, @function

// void jacobi1d(long tsteps, long n, double *A, double *B)
// rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15          // tsteps
    movq    %rsi, %r14          // n
    movq    %rdx, %r12          // A
    movq    %rcx, %r13          // B

    // Compute n-2 (number of interior points)
    leaq    -2(%r14), %r11      // r11 = n-2

    // Vector loop count: floor((n-2)/8)
    movq    %r11, %rax
    shrq    $3, %rax
    movq    %rax, %r10          // r10 = vector count

    // Remainder: (n-2) % 8
    movq    %r11, %rcx
    andq    $7, %rcx            // rcx = remainder

    // Main tstep loop
    xorl    %ebx, %ebx          // tstep index
tloop:
    cmpq    %r15, %rbx
    jge     done

    // === Step 1: B_i = (A_{i-1} + A_i + A_{i+1}) / 3 for i=1..n-2 ===

    // Vector part
    xorl    %r8d, %r8d          // i = 0 (vector index, each iteration processes 8 elements)
    movq    %r10, %r9
    testq   %r9, %r9
    je      scalar_B

vec_B:
    // For vector index i, we process B[i+1 .. i+8] using A[i .. i+9]
    // First vector element: B[1] = (A[0] + A[1] + A[2]) / 3
    vmovupd (%r12,%r8,8), %ymm0     // A[i]     = A[0..7]     for i=0
    vmovupd 8(%r12,%r8,8), %ymm1    // A[i+1]   = A[1..8]
    vmovupd 16(%r12,%r8,8), %ymm2   // A[i+2]   = A[2..9]

    vaddpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm0
    vmulpd  .Lone_third(%rip), %ymm0, %ymm0
    // Store to B[i+1 .. i+8]
    vmovupd %ymm0, (%r13,%r8,8)

    addq    $8, %r8
    decq    %r9
    jnz     vec_B

    // Scalar remainder
scalar_B:
    movq    %rcx, %r9
    testq   %r9, %r9
    je      A_step

    // Start index for remainder: r8 is current vector index (multiple of 8)
    // Remaining elements: start from r8+1
    movq    %r8, %rsi
    addq    $1, %rsi            // rsi = first interior index for remainder

sB_loop:
    movsd   -8(%r12,%rsi,8), %xmm0  // A[i-1]
    addsd   (%r12,%rsi,8), %xmm0    // + A[i]
    addsd   8(%r12,%rsi,8), %xmm0   // + A[i+1]
    mulsd   .Lone_third(%rip), %xmm0
    movsd   %xmm0, (%r13,%rsi,8)
    incq    %rsi
    decq    %r9
    jnz     sB_loop

    // === Step 2: A_i = (B_{i-1} + B_i + B_{i+1}) / 3 for i=1..n-2 ===
A_step:
    xorl    %r8d, %r8d
    movq    %r10, %r9
    testq   %r9, %r9
    je      scalar_A

vec_A:
    vmovupd (%r13,%r8,8), %ymm0     // B[i]     = B[0..7]     for i=0
    vmovupd 8(%r13,%r8,8), %ymm1    // B[i+1]   = B[1..8]
    vmovupd 16(%r13,%r8,8), %ymm2   // B[i+2]   = B[2..9]

    vaddpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm0
    vmulpd  .Lone_third(%rip), %ymm0, %ymm0
    vmovupd %ymm0, (%r12,%r8,8)     // Store to A[i+1..i+8]

    addq    $8, %r8
    decq    %r9
    jnz     vec_A

scalar_A:
    movq    %rcx, %r9
    testq   %r9, %r9
    je      next_tstep

    movq    %r8, %rsi
    addq    $1, %rsi

sA_loop:
    movsd   -8(%r13,%rsi,8), %xmm0  // B[i-1]
    addsd   (%r13,%rsi,8), %xmm0    // + B[i]
    addsd   8(%r13,%rsi,8), %xmm0   // + B[i+1]
    mulsd   .Lone_third(%rip), %xmm0
    movsd   %xmm0, (%r12,%rsi,8)
    incq    %rsi
    decq    %r9
    jnz     sA_loop

next_tstep:
    incq    %rbx
    jmp     tloop

done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.Lone_third:
    .double 0.33333333333333333333
