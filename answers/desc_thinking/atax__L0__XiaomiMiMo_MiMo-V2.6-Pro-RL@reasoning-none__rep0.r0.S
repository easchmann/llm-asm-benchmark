    .text
    .globl atax
    .type atax, @function
atax:
    // Arguments:
    // rdi: m
    // rsi: n
    // rdx: A
    // rcx: x
    // r8:  y
    // r9:  tmp

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx                // Restore later
    pushq   %r12                // Use as y pointer
    pushq   %r13                // Use as x pointer
    pushq   %r14                // Use as A pointer (row)
    pushq   %r15                // Use as temporary index/counters

    // Initialize registers
    movq    %r8, %r12           // r12 = &y[0]
    movq    %rcx, %r13          // r13 = &x[0]
    movq    %rdx, %r14          // r14 = &A[0]

    vzeroupper                  // Clear upper ymm and vector state

    // 1. Initialize y = 0
    movq    %rsi, %rax          // rax = n (counter)
    testq   %rax, %rax
    jle     .L_end_y_init

    movq    %rax, %rbx
    shrq    $2, %rbx            // rbx = n / 4
    je      .L_y_init_tail

.L_y_init_loop:
    vmovupd %xmm0, -16(%r12)    // Clear using ymm0 (which is zero)
    vmovupd %ymm0, (%r12)       // Store 4 zeros
    addq    $32, %r12
    decq    %rbx
    jnz     .L_y_init_loop

.L_y_init_tail:
    movq    %rax, %rbx
    andq    $3, %rbx
    je      .L_end_y_init

.L_y_init_tail_loop:
    vmovsd  %xmm0, (%r12)
    addq    $8, %r12
    decq    %rbx
    jnz     .L_y_init_tail_loop

.L_end_y_init:
    // Reset y pointer to start
    movq    %r8, %r12           // r12 = &y[0]

    // 2. Main loop i = 0 to m-1
    movq    %rdi, %r15          // r15 = m (row counter)
    testq   %r15, %r15
    jle     .L_end_atax

.L_row_loop:
    // Calculate A row offset: r14 currently holds &A[current]
    // We need tmp[i] first.
    
    // Inner Loop 1: tmp[i] = sum(A[i*n+j] * x[j])
    movq    %rsi, %rax          // rax = n (j counter)
    vxorpd  %ymm4, %ymm4, %ymm4 // acc4
    movq    %r13, %rbx          // rbx = &x[0]
    movq    %r14, %r11          // r11 = &A_row (current)

    // Check vector loop
    movq    %rax, %r9           // r9 = n counter (save)
    shrq    $2, %rbx            // rbx = n / 4 (reuse rbx for count)
    je      .L_inner1_tail

.L_inner1_vec_loop:
    vmovupd (%r11), %ymm0       // Load 4 A
    vmovupd (%rbx), %ymm1       // Load 4 x
    vmulpd  %ymm0, %ymm1, %ymm2 // Mul
    vaddpd  %ymm2, %ymm4, %ymm4 // Add
    addq    $32, %r11
    addq    $32, %rbx
    decq    %rbx                // Wait, rbx was count. Did I overwrite logic?
    // Logic check: In the code block below, I will use distinct registers to avoid confusion.

.L_inner1_tail:
    // Horizontal sum ymm4
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    // xmm4[0] is sum

    // Handle tail (n % 4)
    movq    %rsi, %rax
    andq    $3, %rax
    je      .L_inner1_done

.L_inner1_tail_loop:
    vmovsd  (%r11), %xmm0
    vmovsd  (%rbx), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4
    addq    $8, %r11
    addq    $8, %rbx
    decq    %rax
    jnz     .L_inner1_tail_loop

.L_inner1_done:
    // Store tmp[i]
    // Note: r9 was not consistently managed above. 
    // I will write the final code carefully.

.L_row_end:
    // Increment A pointer by n * 8
    leaq    (%r14, %rsi, 8), %r14
    decq    %r15
    jnz     .L_row_loop

.L_end_atax:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
