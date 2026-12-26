    .text
    .globl jacobi1d
    .type jacobi1d, @function

// void jacobi1d(long tsteps, long n, double *A, double *B)
// rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    // Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // n - 2  => number of interior elements
    leaq    -2(%rsi), %r9          // r9 = n-2
    // We'll process interior elements with vector loop, but first handle small n
    cmpq    $8, %r9
    jb      .Lscalar_init

    // Vectorized version for n sufficiently large (n-2 >= 8)
    // We will work on indices i=1 to i=n-2 inclusive.
    // Use AVX2 (4 doubles per iteration), so need n-2 >= 4 to have at least one vector.
    // We already have >=8.

    // Prepare for vector loops:
    movq    %r9, %r10              // r10 = count of interior elements
    xorl    %r11d, %r11d           // loop index i (0-based) for interior elements offset 1

    // Main tsteps loop
.Ltloop_vec:
    // ---------- Update B from A ----------
    // For i from 1 to n-2:
    // B[i] = (A[i-1] + A[i] + A[i+1]) * (1/3)
    // We will load A[i-1], A[i], A[i+1] and compute.
    // Start at A+1 for A[i], A+0 for A[i-1], A+2 for A[i+1]
    movq    %rdx, %r8              // r8 = A base
    leaq    8(%r8), %r12           // A[1] pointer
    leaq    (%r8), %r13            // A[0] pointer
    leaq    16(%r8), %r14          // A[2] pointer

    movq    %rcx, %r15             // B base
    leaq    8(%r15), %r15          // B[1] pointer

    movq    %r9, %r10              // remaining elements count
    xorl    %r11d, %r11d           // i = 0

.LB_from_A_vec:
    cmpq    $4, %r10
    jb      .LB_from_A_scalar_tail

    // Load A[i-1], A[i], A[i+1] (3 vectors)
    vmovupd (%r13,%r11,8), %ymm0   // A[i-1] (i offset, but A index i-1)
    vmovupd (%r12,%r11,8), %ymm1   // A[i]
    vmovupd (%r14,%r11,8), %ymm2   // A[i+1]

    // Add them
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0

    // Multiply by 1/3
    vmovupd .Lone_third(%rip), %ymm3
    vmulpd  %ymm3, %ymm0, %ymm0

    // Store to B[i]
    vmovupd %ymm0, (%r15,%r11,8)

    addq    $4, %r11
    subq    $4, %r10
    jmp     .LB_from_A_vec

.LB_from_A_scalar_tail:
    // Handle remaining 0-3 elements
    cmpq    $0, %r10
    je      .Lupdate_A_from_B_vec

.LB_from_A_scalar:
    movsd   (%r13,%r11,8), %xmm0  // A[i-1]
    addsd   (%r12,%r11,8), %xmm0  // + A[i]
    addsd   (%r14,%r11,8), %xmm0  // + A[i+1]
    mulsd   .Lone_third_s(%rip), %xmm0
    movsd   %xmm0, (%r15,%r11,8)
    incq    %r11
    decq    %r10
    jnz     .LB_from_A_scalar

.Lupdate_A_from_B_vec:
    // ---------- Update A from B (just computed) ----------
    // For i from 1 to n-2:
    // A[i] = (B[i-1] + B[i] + B[i+1]) * (1/3)
    // B is now updated in first half.
    // Reset pointers
    movq    %rcx, %r8              // B base
    leaq    8(%r8), %r12           // B[1]
    leaq    (%r8), %r13            // B[0]
    leaq    16(%r8), %r14          // B[2]

    movq    %rdx, %r15             // A base
    leaq    8(%r15), %r15          // A[1]

    movq    %r9, %r10              // count
    xorl    %r11d, %r11d

.LA_from_B_vec:
    cmpq    $4, %r10
    jb      .LA_from_B_scalar_tail

    vmovupd (%r13,%r11,8), %ymm0   // B[i-1]
    vmovupd (%r12,%r11,8), %ymm1   // B[i]
    vmovupd (%r14,%r11,8), %ymm2   // B[i+1]

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0

    vmovupd .Lone_third(%rip), %ymm3
    vmulpd  %ymm3, %ymm0, %ymm0

    vmovupd %ymm0, (%r15,%r11,8)

    addq    $4, %r11
    subq    $4, %r10
    jmp     .LA_from_B_vec

.LA_from_B_scalar_tail:
    cmpq    $0, %r10
    je      .Lnext_tstep_vec

.LA_from_B_scalar:
    movsd   (%r13,%r11,8), %xmm0
    addsd   (%r12,%r11,8), %xmm0
    addsd   (%r14,%r11,8), %xmm0
    mulsd   .Lone_third_s(%rip), %xmm0
    movsd   %xmm0, (%r15,%r11,8)
    incq    %r11
    decq    %r10
    jnz     .LA_from_B_scalar

.Lnext_tstep_vec:
    decq    %rdi
    jnz     .Ltloop_vec
    jmp     .Ldone

.Lscalar_init:
    // n is small (< 8 interior elements), do scalar loops
    movq    %r9, %r10              // count
    xorl    %r11d, %r11d

.Ltloop_scalar:
    // B update
    movq    %rdx, %r8
    leaq    8(%r8), %r12           // A[1]
    leaq    (%r8), %r13            // A[0]
    leaq    16(%r8), %r14          // A[2]
    movq    %rcx, %r15
    leaq    8(%r15), %r15          // B[1]

    movq    %r9, %r10
    xorl    %r11d, %r11d

.LB_from_A_scalar_small:
    movsd   (%r13,%r11,8), %xmm0
    addsd   (%r12,%r11,8), %xmm0
    addsd   (%r14,%r11,8), %xmm0
    mulsd   .Lone_third_s(%rip), %xmm0
    movsd   %xmm0, (%r15,%r11,8)
    incq    %r11
    decq    %r10
    jnz     .LB_from_A_scalar_small

    // A update
    movq    %rcx, %r8
    leaq    8(%r8), %r12           // B[1]
    leaq    (%r8), %r13            // B[0]
    leaq    16(%r8), %r14          // B[2]
    movq    %rdx, %r15
    leaq    8(%r15), %r15          // A[1]

    movq    %r9, %r10
    xorl    %r11d, %r11d

.LA_from_B_scalar_small:
    movsd   (%r13,%r11,8), %xmm0
    addsd   (%r12,%r11,8), %xmm0
    addsd   (%r14,%r11,8), %xmm0
    mulsd   .Lone_third_s(%rip), %xmm0
    movsd   %xmm0, (%r15,%r11,8)
    incq    %r11
    decq    %r10
    jnz     .LA_from_B_scalar_small

    decq    %rdi
    jnz     .Ltloop_scalar

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.section .rodata
.align 32
.Lone_third:
    .double 0.3333333333333333333333333333
    .double 0.3333333333333333333333333333
    .double 0.3333333333333333333333333333
    .double 0.3333333333333333333333333333
.Lone_third_s:
    .double 0.3333333333333333333333333333

.size jacobi1d, .-jacobi1d
