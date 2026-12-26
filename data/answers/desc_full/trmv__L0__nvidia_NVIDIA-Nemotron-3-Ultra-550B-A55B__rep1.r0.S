.text
.globl trmv
.type trmv, @function
.align 16
trmv:
    // Prologue: save callee-saved registers we use (rbx, rbp)
    pushq   %rbx
    pushq   %rbp

    // Register assignment:
    // rdi = n (initially), then y_base
    // rsi = L (initially), then stride
    // rdx = x (initially), then x_ptr
    // rcx = y (initially), then row0_ptr
    // r8  = i
    // r9  = n
    // r10 = L_base / temp
    // r11 = x_base
    // rax = row1_ptr
    // rbx = row2_ptr
    // rbp = row3_ptr
    // xmm/ymm:
    //   ymm0-ymm3: vector accumulators for 4 rows
    //   ymm8: x vector load
    //   xmm4-xmm7: scalar accumulators for 4 rows
    //   xmm9: scalar x value
    //   xmm10: temp for horizontal reduction

    // Save arguments into our working registers
    movq    %rdi, %r9          // r9 = n
    movq    %rsi, %r10         // r10 = L_base
    movq    %rdx, %r11         // r11 = x_base
    movq    %rcx, %rdi         // rdi = y_base

    // Compute stride = n * 8
    leaq    (%r9,%r9,4), %rsi  // rsi = n*8 (stride)

    // Initialize row pointers for first block (i=0)
    movq    %r10, %rcx         // row0_ptr = L_base
    leaq    (%r10,%rsi), %rax  // row1_ptr = L_base + stride
    leaq    (%r10,%rsi,2), %rbx// row2_ptr = L_base + 2*stride
    leaq    (%r10,%rsi,4), %rbp// row3_ptr = L_base + 4*stride? Wait, 3*stride.
    // Correction: row3_ptr = L_base + 3*stride
    leaq    (%r10,%rsi,2), %rbp
    addq    %rsi, %rbp         // now rbp = L_base + 3*stride

    xorq    %r8, %r8           // i = 0

    // If n < 4, skip main loop
    cmpq    $4, %r9
    jl      .Lcleanup

.Louter:
    // Check if we have at least 4 rows left (i+4 <= n)
    leaq    4(%r8), %r10
    cmpq    %r10, %r9
    jg      .Lcleanup

    // --- Process 4 rows: i, i+1, i+2, i+3 ---
    // Common length = i+1
    // Vector loop up to vec_limit = (i+1) & ~3
    movq    %r8, %r10
    incq    %r10
    andq    $-4, %r10          // r10 = vec_limit
    shrq    $2, %r10           // r10 = vec_count (vec_limit/4)

    // Initialize accumulators
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %xmm4, %xmm4, %xmm4
    vxorpd  %xmm5, %xmm5, %xmm5
    vxorpd  %xmm6, %xmm6, %xmm6
    vxorpd  %xmm7, %xmm7, %xmm7

    // x_ptr starts at x_base
    movq    %r11, %rdx

    testq   %r10, %r10
    jz      .Lscalar_common

.Lvec_loop:
    vmovupd (%rdx), %ymm8              // load 4 x values
    vfmadd231pd (%rcx), %ymm8, %ymm0   // row0
    vfmadd231pd (%rax), %ymm8, %ymm1   // row1
    vfmadd231pd (%rbx), %ymm8, %ymm2   // row2
    vfmadd231pd (%rbp), %ymm8, %ymm3   // row3
    addq    $32, %rcx
    addq    $32, %rax
    addq    $32, %rbx
    addq    $32, %rbp
    addq    $32, %rdx
    decq    %r10
    jnz     .Lvec_loop

.Lscalar_common:
    // Remainder of common part: (i+1) % 4 elements
    movq    %r8, %r10
    incq    %r10
    andq    $3, %r10           // r10 = remainder count (0..3)
    testq   %r10, %r10
    jz      .Ltails

.Lscalar_common_loop:
    vmovsd  (%rdx), %xmm9
    vfmadd231sd (%rcx), %xmm9, %xmm4
    vfmadd231sd (%rax), %xmm9, %xmm5
    vfmadd231sd (%rbx), %xmm9, %xmm6
    vfmadd231sd (%rbp), %xmm9, %xmm7
    addq    $8, %rcx
    addq    $8, %rax
    addq    $8, %rbx
    addq    $8, %rbp
    addq    $8, %rdx
    decq    %r10
    jnz     .Lscalar_common_loop

.Ltails:
    // Row1 (i+1) has 1 extra element
    vmovsd  (%rdx), %xmm9
    vfmadd231sd (%rax), %xmm9, %xmm5
    addq    $8, %rax
    addq    $8, %rdx

    // Row2 (i+2) has 2 extra elements
    vmovsd  (%rdx), %xmm9
    vfmadd231sd (%rbx), %xmm9, %xmm6
    addq    $8, %rbx
    addq    $8, %rdx
    vmovsd  (%rdx), %xmm9
    vfmadd231sd (%rbx), %xmm9, %xmm6
    addq    $8, %rbx
    addq    $8, %rdx

    // Row3 (i+3) has 3 extra elements
    vmovsd  (%rdx), %xmm9
    vfmadd231sd (%rbp), %xmm9, %xmm7
    addq    $8, %rbp
    addq    $8, %rdx
    vmovsd  (%rdx), %xmm9
    vfmadd231sd (%rbp), %xmm9, %xmm7
    addq    $8, %rbp
    addq    $8, %rdx
    vmovsd  (%rdx), %xmm9
    vfmadd231sd (%rbp), %xmm9, %xmm7
    addq    $8, %rbp
    addq    $8, %rdx

    // Horizontal reduction of vector accumulators + add scalar accumulators
    // Row0
    vextractf128 $1, %ymm0, %xmm10
    vaddpd       %xmm10, %xmm0, %xmm0
    vhaddpd      %xmm0, %xmm0, %xmm0
    vaddsd       %xmm4, %xmm0, %xmm0
    vmovsd       %xmm0, (%rdi,%r8,8)

    // Row1
    vextractf128 $1, %ymm1, %xmm10
    vaddpd       %xmm10, %xmm1, %xmm1
    vhaddpd      %xmm1, %xmm1, %xmm1
    vaddsd       %xmm5, %xmm1, %xmm1
    vmovsd       %xmm1, 8(%rdi,%r8,8)

    // Row2
    vextractf128 $1, %ymm2, %xmm10
    vaddpd       %xmm10, %xmm2, %xmm2
    vhaddpd      %xmm2, %xmm2, %xmm2
    vaddsd       %xmm6, %xmm2, %xmm2
    vmovsd       %xmm2, 16(%rdi,%r8,8)

    // Row3
    vextractf128 $1, %ymm3, %xmm10
    vaddpd       %xmm10, %xmm3, %xmm3
    vhaddpd      %xmm3, %xmm3, %xmm3
    vaddsd       %xmm7, %xmm3, %xmm3
    vmovsd       %xmm3, 24(%rdi,%r8,8)

    // Advance row pointers by 4*stride for next block
    leaq    (%rcx,%rsi,4), %rcx
    leaq    (%rax,%rsi,4), %rax
    leaq    (%rbx,%rsi,4), %rbx
    leaq    (%rbp,%rsi,4), %rbp

    addq    $4, %r8
    jmp     .Louter

// --- Cleanup: process remaining 1-3 rows sequentially ---
.Lcleanup:
    cmpq    %r9, %r8
    jge     .Ldone

.Lcleanup_loop:
    // Single row processing for row i (rcx points to its start)
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %xmm4, %xmm4, %xmm4

    // Vector part
    movq    %r8, %r10
    incq    %r10
    andq    $-4, %r10
    shrq    $2, %r10           // vec_count
    movq    %r11, %rdx         // x_ptr = x_base

    testq   %r10, %r10
    jz      .Lcleanup_scalar

.Lcleanup_vec_loop:
    vmovupd (%rdx), %ymm8
    vfmadd231pd (%rcx), %ymm8, %ymm0
    addq    $32, %rcx
    addq    $32, %rdx
    decq    %r10
    jnz     .Lcleanup_vec_loop

.Lcleanup_scalar:
    // Scalar remainder: (i+1) % 4 elements
    movq    %r8, %r10
    incq    %r10
    andq    $3, %r10
    testq   %r10, %r10
    jz      .Lcleanup_store

.Lcleanup_scalar_loop:
    vmovsd  (%rdx), %xmm9
    vfmadd231sd (%rcx), %xmm9, %xmm4
    addq    $8, %rcx
    addq    $8, %rdx
    decq    %r10
    jnz     .Lcleanup_scalar_loop

.Lcleanup_store:
    // Reduce vector accumulator and add scalar
    vextractf128 $1, %ymm0, %xmm10
    vaddpd       %xmm10, %xmm0, %xmm0
    vhaddpd      %xmm0, %xmm0, %xmm0
    vaddsd       %xmm4, %xmm0, %xmm0
    vmovsd       %xmm0, (%rdi,%r8,8)

    // Next row
    addq    $1, %r8
    addq    %rsi, %rcx         // rcx += stride
    cmpq    %r9, %r8
    jl      .Lcleanup_loop

.Ldone:
    // Epilogue
    popq    %rbp
    popq    %rbx
    ret

.size trmv, .-trmv
