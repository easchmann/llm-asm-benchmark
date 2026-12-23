.text
.globl trmv
.type trmv, @function
.align 16
trmv:
    // Prologue: save callee-saved registers we will use (RBX, RBP, R12, R13, R14, R15)
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Register assignment (System V ABI):
    // RDI = n (input)  -> R9
    // RSI = L (input)  -> R10
    // RDX = x (input)  -> R11
    // RCX = y (input)  -> RDI
    // R8  = i (block index, multiple of 4)
    // R9  = n
    // R10 = L_base
    // R11 = x_base
    // RDI = y_base
    // RSI = stride (n * 8)
    // R12 = common_end_ptr (x_base + (i+1)*8)
    // R13 = row0_ptr
    // R14 = row1_ptr
    // R15 = row2_ptr
    // RBP = row3_ptr
    // RBX = vec_count / loop counter
    // RDX = x_ptr (running pointer into x)
    // RAX, RCX = temporaries
    // YMM0-YMM3 = vector accumulators for 4 rows
    // XMM4-XMM7 = scalar accumulators for 4 rows
    // YMM8      = vector load of x elements
    // XMM8      = scalar load of x element
    // XMM9      = temporary for horizontal reduction

    // Save arguments into non-volatile registers
    movq    %rdi, %r9          // R9 = n
    movq    %rsi, %r10         // R10 = L_base
    movq    %rdx, %r11         // R11 = x_base
    movq    %rcx, %rdi         // RDI = y_base

    // Compute stride = n * 8 (bytes per row)
    leaq    (%r9,%r9,4), %rsi  // RSI = n * 8

    xorq    %r8, %r8           // R8 = i = 0

    // Check if n < 4, skip main loop
    cmpq    $4, %r9
    jl      .Lcleanup

// Main loop: process 4 rows at a time (i, i+1, i+2, i+3)
.align 16
.Louter:
    // Check if at least 4 rows remain (i + 4 <= n)
    leaq    4(%r8), %rax
    cmpq    %rax, %r9
    jl      .Lcleanup          // if (i+4 > n) goto cleanup

    // Compute row pointers for this block of 4 rows
    // row0 = L_base + i * stride
    movq    %r8, %rax
    imulq   %rsi, %rax         // RAX = i * stride
    addq    %r10, %rax         // RAX = row0_ptr
    movq    %rax, %r13         // R13 = row0_ptr
    // row1 = row0 + stride
    leaq    (%rax,%rsi), %rbx  // RBX = row1_ptr (temp)
    movq    %rbx, %r14         // R14 = row1_ptr
    // row2 = row1 + stride
    leaq    (%rbx,%rsi), %rcx  // RCX = row2_ptr (temp)
    movq    %rcx, %r15         // R15 = row2_ptr
    // row3 = row2 + stride
    leaq    (%rcx,%rsi), %rbp  // RBP = row3_ptr

    // Common length for vector/scalar common part = i + 1
    // Compute end pointer for common part: x_base + (i+1)*8
    leaq    8(%r11,%r8,8), %r12  // R12 = common_end_ptr

    // Initialize vector accumulators to zero
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    // Initialize scalar accumulators to zero
    vxorpd  %xmm4, %xmm4, %xmm4
    vxorpd  %xmm5, %xmm5, %xmm5
    vxorpd  %xmm6, %xmm6, %xmm6
    vxorpd  %xmm7, %xmm7, %xmm7

    // x_ptr starts at x_base
    movq    %r11, %rdx         // RDX = x_ptr

    // Vector loop over common prefix (j = 0 .. i, step 4)
    // vec_count = (i + 1) / 4
    movq    %r8, %rax
    incq    %rax               // RAX = i + 1
    shrq    $2, %rax           // RAX = vec_count
    movq    %rax, %rbx         // RBX = vec_count
    testq   %rbx, %rbx
    jz      .Lscalar_common

.align 16
.Lvec_loop:
    vmovupd (%rdx), %ymm8              // Load 4 x values (x[j..j+3])
    vfmadd231pd (%r13), %ymm8, %ymm0   // row0: acc0 += L[row0+j] * x_vec
    vfmadd231pd (%r14), %ymm8, %ymm1   // row1: acc1 += L[row1+j] * x_vec
    vfmadd231pd (%r15), %ymm8, %ymm2   // row2: acc2 += L[row2+j] * x_vec
    vfmadd231pd (%rbp), %ymm8, %ymm3   // row3: acc3 += L[row3+j] * x_vec
    addq    $32, %r13                  // row0_ptr += 32
    addq    $32, %r14                  // row1_ptr += 32
    addq    $32, %r15                  // row2_ptr += 32
    addq    $32, %rbp                  // row3_ptr += 32
    addq    $32, %rdx                  // x_ptr += 32
    decq    %rbx
    jnz     .Lvec_loop

// Scalar loop for remainder of common prefix (j = vec_count*4 .. i)
// Loop while x_ptr < common_end_ptr (R12)
.Lscalar_common:
    cmpq    %r12, %rdx
    jae     .Lrow1_tail

.align 16
.Lscalar_common_loop:
    vmovsd  (%rdx), %xmm8              // Load x[j]
    vfmadd231sd (%r13), %xmm8, %xmm4   // row0 scalar acc
    vfmadd231sd (%r14), %xmm8, %xmm5   // row1 scalar acc
    vfmadd231sd (%r15), %xmm8, %xmm6   // row2 scalar acc
    vfmadd231sd (%rbp), %xmm8, %xmm7   // row3 scalar acc
    addq    $8, %r13
    addq    $8, %r14
    addq    $8, %r15
    addq    $8, %rbp
    addq    $8, %rdx
    cmpq    %r12, %rdx
    jb      .Lscalar_common_loop

// Tail handling for rows 1,2,3 (extra columns beyond i)
// rdx now points to x[i+1] (tail_base). Do not advance rdx across tails.
.Lrow1_tail:
    // Row 1 (index i+1) has one extra element at j = i+1
    vmovsd  (%rdx), %xmm8
    vfmadd231sd (%r14), %xmm8, %xmm5
    addq    $8, %r14

.Lrow2_tail:
    // Row 2 (i+2) has two extra elements: j = i+1, i+2
    vmovsd  (%rdx), %xmm8          // x[i+1]
    vfmadd231sd (%r15), %xmm8, %xmm6
    addq    $8, %r15
    vmovsd  8(%rdx), %xmm8         // x[i+2]
    vfmadd231sd (%r15), %xmm8, %xmm6
    addq    $8, %r15

.Lrow3_tail:
    // Row 3 (i+3) has three extra elements: j = i+1, i+2, i+3
    vmovsd  (%rdx), %xmm8          // x[i+1]
    vfmadd231sd (%rbp), %xmm8, %xmm7
    addq    $8, %rbp
    vmovsd  8(%rdx), %xmm8         // x[i+2]
    vfmadd231sd (%rbp), %xmm8, %xmm7
    addq    $8, %rbp
    vmovsd  16(%rdx), %xmm8        // x[i+3]
    vfmadd231sd (%rbp), %xmm8, %xmm7
    addq    $8, %rbp

    // Horizontal reduction of vector accumulators (YMM0-YMM3) to scalar
    // Add to scalar accumulators (XMM4-XMM7)
    // Row 0: YMM0 -> XMM4
    vextractf128 $1, %ymm0, %xmm9
    vaddpd   %xmm9, %xmm0, %xmm0
    vhaddpd  %xmm0, %xmm0, %xmm0
    vhaddpd  %xmm0, %xmm0, %xmm0
    vaddsd   %xmm0, %xmm4, %xmm4

    // Row 1: YMM1 -> XMM5
    vextractf128 $1, %ymm1, %xmm9
    vaddpd   %xmm9, %xmm1, %xmm1
    vhaddpd  %xmm1, %xmm1, %xmm1
    vhaddpd  %xmm1, %xmm1, %xmm1
    vaddsd   %xmm1, %xmm5, %xmm5

    // Row 2: YMM2 -> XMM6
    vextractf128 $1, %ymm2, %xmm9
    vaddpd   %xmm9, %xmm2, %xmm2
    vhaddpd  %xmm2, %xmm2, %xmm2
    vhaddpd  %xmm2, %xmm2, %xmm2
    vaddsd   %xmm2, %xmm6, %xmm6

    // Row 3: YMM3 -> XMM7
    vextractf128 $1, %ymm3, %xmm9
    vaddpd   %xmm9, %xmm3, %xmm3
    vhaddpd  %xmm3, %xmm3, %xmm3
    vhaddpd  %xmm3, %xmm3, %xmm3
    vaddsd   %xmm3, %xmm7, %xmm7

    // Store results to y[i], y[i+1], y[i+2], y[i+3]
    vmovsd  %xmm4, (%rdi,%r8,8)
    vmovsd  %xmm5, 8(%rdi,%r8,8)
    vmovsd  %xmm6, 16(%rdi,%r8,8)
    vmovsd  %xmm7, 24(%rdi,%r8,8)

    // Increment i by 4
    addq    $4, %r8
    jmp     .Louter

// Cleanup: process remaining rows (0 to 3) one by one
.align 16
.Lcleanup:
    cmpq    %r8, %r9
    je      .Ldone           // if i == n, done

    // Process row i (scalar loop j=0..i)
    // Row pointer = L_base + i * stride
    movq    %r8, %rax
    imulq   %rsi, %rax
    addq    %r10, %rax       // RAX = row_ptr
    movq    %r11, %rdx       // RDX = x_ptr = x_base
    vxorpd  %xmm4, %xmm4, %xmm4  // Scalar accumulator in XMM4

    // Vectorized part for this row (j=0..i, step 4)
    // vec_count = (i + 1) / 4
    movq    %r8, %rcx
    incq    %rcx             // RCX = i + 1
    movq    %rcx, %rbx
    shrq    $2, %rbx         // RBX = vec_count
    testq   %rbx, %rbx
    jz      .Lscalar_cleanup

    // Zero vector accumulator
    vxorpd  %ymm0, %ymm0, %ymm0

.align 16
.Lvec_cleanup:
    vmovupd (%rdx), %ymm8
    vfmadd231pd (%rax), %ymm8, %ymm0
    addq    $32, %rax
    addq    $32, %rdx
    decq    %rbx
    jnz     .Lvec_cleanup

    // Horizontal reduction of YMM0 to scalar (add to XMM4)
    vextractf128 $1, %ymm0, %xmm9
    vaddpd   %xmm9, %xmm0, %xmm0
    vhaddpd  %xmm0, %xmm0, %xmm0
    vhaddpd  %xmm0, %xmm0, %xmm0
    vaddsd   %xmm0, %xmm4, %xmm4

    // Scalar remainder ( (i+1) % 4 )
    andq    $3, %rcx         // RCX = scalar_remainder
    testq   %rcx, %rcx
    jz      .Lstore_cleanup

.align 16
.Lscalar_cleanup:
    vmovsd  (%rdx), %xmm8
    vfmadd231sd (%rax), %xmm8, %xmm4
    addq    $8, %rax
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar_cleanup

.Lstore_cleanup:
    vmovsd  %xmm4, (%rdi,%r8,8)
    incq    %r8
    jmp     .Lcleanup

.Ldone:
    // Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size trmv, .-trmv
