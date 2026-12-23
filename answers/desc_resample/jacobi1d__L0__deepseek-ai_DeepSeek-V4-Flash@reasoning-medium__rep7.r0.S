    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    // Save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Save arguments in non-volatile registers
    movq    %rdi, %r12          // tsteps
    movq    %rsi, %r13          // n
    movq    %rdx, %r14          // A
    movq    %rcx, %r15          // B

    // count = n - 2 (number of interior elements to compute)
    leaq    -2(%r13), %rbx

    // Outer loop over tsteps
    xorq    %r11, %r11          // t = 0
.Ltloop:
    cmpq    %r12, %r11
    jge     .Ldone

    // ---------- Update B from A ----------
    // Set pointers for i = 1 (first interior element)
    movq    %r14, %rcx          // p1 = A[0]
    leaq    8(%r14), %rdx       // p2 = A[1]
    leaq    16(%r14), %rsi      // p3 = A[2]
    leaq    8(%r15), %rdi       // dest = B[1]

    // Compute block_count = count / 4 and rem = count % 4
    movq    %rbx, %r8
    sarq    $2, %r8             // block_count
    movq    %rbx, %r9
    andq    $3, %r9             // rem

    testq   %r8, %r8
    jz      .LB_tail            // if no full blocks, go to scalar tail

.LB_vector:
    // Load three overlapping vectors from A
    vmovupd (%rcx), %ymm0       // A[i-1]..A[i+2]
    vmovupd (%rdx), %ymm1       // A[i]..A[i+3]
    vmovupd (%rsi), %ymm2       // A[i+1]..A[i+4]
    // Sum them
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    // Divide by 3.0
    vdivpd  .Lc3(%rip), %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)       // store to B

    // Advance all pointers by 4 doubles (32 bytes)
    addq    $32, %rcx
    addq    $32, %rdx
    addq    $32, %rsi
    addq    $32, %rdi

    decq    %r8
    jnz     .LB_vector

.LB_tail:
    // Scalar tail for B update (rem elements)
    testq   %r9, %r9
    jz      .LB_done

.LB_scalar:
    // B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    movsd   (%rcx), %xmm0       // A[i-1]
    addsd   (%rdx), %xmm0       // + A[i]
    addsd   (%rsi), %xmm0       // + A[i+1]
    divsd   .Lc3(%rip), %xmm0   // / 3.0
    movsd   %xmm0, (%rdi)       // store B[i]

    addq    $8, %rcx
    addq    $8, %rdx
    addq    $8, %rsi
    addq    $8, %rdi

    decq    %r9
    jnz     .LB_scalar

.LB_done:

    // ---------- Update A from B ----------
    // Set pointers for i = 1 again (source = B, dest = A)
    movq    %r15, %rcx          // p1 = B[0]
    leaq    8(%r15), %rdx       // p2 = B[1]
    leaq    16(%r15), %rsi      // p3 = B[2]
    leaq    8(%r14), %rdi       // dest = A[1]

    // Reset block_count and rem
    movq    %rbx, %r8
    sarq    $2, %r8             // block_count
    movq    %rbx, %r9
    andq    $3, %r9             // rem

    testq   %r8, %r8
    jz      .LA_tail

.LA_vector:
    vmovupd (%rcx), %ymm0       // B[i-1]..B[i+2]
    vmovupd (%rdx), %ymm1       // B[i]..B[i+3]
    vmovupd (%rsi), %ymm2       // B[i+1]..B[i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  .Lc3(%rip), %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)       // store to A

    addq    $32, %rcx
    addq    $32, %rdx
    addq    $32, %rsi
    addq    $32, %rdi

    decq    %r8
    jnz     .LA_vector

.LA_tail:
    testq   %r9, %r9
    jz      .LA_done

.LA_scalar:
    // A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    movsd   (%rcx), %xmm0       // B[i-1]
    addsd   (%rdx), %xmm0       // + B[i]
    addsd   (%rsi), %xmm0       // + B[i+1]
    divsd   .Lc3(%rip), %xmm0   // / 3.0
    movsd   %xmm0, (%rdi)       // store A[i]

    addq    $8, %rcx
    addq    $8, %rdx
    addq    $8, %rsi
    addq    $8, %rdi

    decq    %r9
    jnz     .LA_scalar

.LA_done:

    // Increment t and loop
    incq    %r11
    jmp     .Ltloop

.Ldone:
    // Clear upper parts of YMM registers (good practice for caller)
    vzeroupper

    // Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 32
.Lc3:
    .double 3.0
    .double 3.0
    .double 3.0
    .double 3.0
    .size jacobi1d, .-jacobi1d
