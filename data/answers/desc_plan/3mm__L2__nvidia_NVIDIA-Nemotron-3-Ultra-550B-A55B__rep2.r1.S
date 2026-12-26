.text
.globl mm3
.type mm3, @function

.macro MATMUL_KERNEL
    // Kernel: Output = Left * Right
    // R12 = M (rows of Left/Output)
    // R13 = N (cols of Right/Output)
    // R14 = K (cols of Left / rows of Right)
    // R15 = Left base pointer
    // RBX = Right base pointer
    // RBP = Output base pointer
    // Clobbers: RAX, RCX, RDX, RSI, RDI, R8, R9, R10, R11, YMM0, YMM1, YMM2

    movq    %r13, %r10            // N
    shrq    $2, %r10              // R10 = N_vec = N / 4

    movq    %rbp, %rdi            // RDI = output_row_start = Output
    movq    %r15, %r9             // R9  = left_row_start = Left
    xorq    %rax, %rax            // RAX = i = 0

.i_loop\@:
    // Zero output row (vector part)
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rdi, %rsi            // RSI = out_vec_ptr
    movq    %r10, %rdx            // RDX = vector counter
    testq   %rdx, %rdx
    jz      .zero_vec_done\@
.zero_vec_loop\@:
    vmovupd %ymm0, (%rsi)
    addq    $32, %rsi
    decq    %rdx
    jnz     .zero_vec_loop\@
.zero_vec_done\@:

    // Zero output row (scalar remainder)
    movq    %r13, %rdx
    andq    $3, %rdx              // RDX = N_rem = N % 4
    testq   %rdx, %rdx
    jz      .zero_scalar_done\@
.zero_scalar_loop\@:
    vmovsd  %xmm0, (%rsi)
    addq    $8, %rsi
    decq    %rdx
    jnz     .zero_scalar_loop\@
.zero_scalar_done\@:

    movq    %rbx, %r8             // R8 = right_row_base = Right

    xorq    %rcx, %rcx            // RCX = k = 0

.k_loop\@:
    vbroadcastsd (%r9), %ymm1     // Broadcast Left[i][k]
    addq    $8, %r9               // Advance Left element pointer

    movq    %rdi, %rsi            // RSI = out_vec_ptr = output_row_start
    movq    %r8, %r11             // R11 = right_vec_ptr = right_row_base

    movq    %r10, %rdx            // Vector loop counter
    testq   %rdx, %rdx
    jz      .vec_done\@
.vec_loop\@:
    vmovupd (%r11), %ymm2                     // Load Right[k][j_vec*4]
    vfmadd231pd (%rsi), %ymm1, %ymm2          // ymm2 = ymm1 * ymm2 + Output[i][j_vec*4]
    vmovupd %ymm2, (%rsi)                     // Store back
    addq    $32, %rsi
    addq    $32, %r11
    decq    %rdx
    jnz     .vec_loop\@
.vec_done\@:

    // Scalar remainder for this k
    movq    %r13, %rdx
    andq    $3, %rdx              // RDX = N_rem
    testq   %rdx, %rdx
    jz      .scalar_done\@
.scalar_loop\@:
    vmovsd  (%r11), %xmm2                     // Load Right[k][j]
    vmulsd  %xmm1, %xmm2, %xmm2               // Multiply by broadcast scalar
    vaddsd  (%rsi), %xmm2, %xmm2              // Add Output[i][j]
    vmovsd  %xmm2, (%rsi)                     // Store
    addq    $8, %rsi
    addq    $8, %r11
    decq    %rdx
    jnz     .scalar_loop\@
.scalar_done\@:

    leaq    (%r8,%r13,8), %r8     // right_row_base += N * 8 (next row of Right)
    incq    %rcx
    cmpq    %r14, %rcx
    jl      .k_loop\@

    leaq    (%rdi,%r13,8), %rdi   // output_row_start += N * 8 (next row of Output)
    // r9 already points to start of next Left row (advanced by K*8 in k-loop)
    incq    %rax
    cmpq    %r12, %rax
    jl      .i_loop\@
.end_kernel\@:
.endm

mm3:
    // Prologue: save callee-saved registers and set up stack frame
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp              // 16-byte alignment (6 pushes = 48 bytes, +8 = 56 ≡ 8 mod 16 -> align to 0)
    subq    $48, %rsp             // Space for 6 register arguments

    // Store register arguments (first 6) to stack
    movq    %rdi, 0(%rsp)         // ni
    movq    %rsi, 8(%rsp)         // nj
    movq    %rdx, 16(%rsp)        // nk
    movq    %rcx, 24(%rsp)        // nl
    movq    %r8, 32(%rsp)         // nm
    movq    %r9, 40(%rsp)         // E

    // Stack arguments (7th-12th) are at fixed offsets from RSP after prologue:
    // Original RSP = current RSP + 104
    // A = [orig+8]  = [rsp+112]
    // B = [orig+16] = [rsp+120]
    // F = [orig+24] = [rsp+128]
    // C = [orig+32] = [rsp+136]
    // D = [orig+40] = [rsp+144]
    // G = [orig+48] = [rsp+152]

    // Kernel 1: E = A * B   (ni x nk) * (nk x nj) -> (ni x nj)
    movq    0(%rsp), %r12         // M = ni
    movq    8(%rsp), %r13         // N = nj
    movq    16(%rsp), %r14        // K = nk
    movq    112(%rsp), %r15       // Left = A
    movq    120(%rsp), %rbx       // Right = B
    movq    40(%rsp), %rbp        // Output = E
    MATMUL_KERNEL

    // Kernel 2: F = C * D   (nj x nm) * (nm x nl) -> (nj x nl)
    movq    8(%rsp), %r12         // M = nj
    movq    24(%rsp), %r13        // N = nl
    movq    32(%rsp), %r14        // K = nm
    movq    136(%rsp), %r15       // Left = C
    movq    144(%rsp), %rbx       // Right = D
    movq    128(%rsp), %rbp       // Output = F
    MATMUL_KERNEL

    // Kernel 3: G = E * F   (ni x nj) * (nj x nl) -> (ni x nl)
    movq    0(%rsp), %r12         // M = ni
    movq    24(%rsp), %r13        // N = nl
    movq    8(%rsp), %r14         // K = nj
    movq    40(%rsp), %r15        // Left = E
    movq    128(%rsp), %rbx       // Right = F
    movq    152(%rsp), %rbp       // Output = G
    MATMUL_KERNEL

    // Epilogue: restore stack and registers
    addq    $56, %rsp             // 48 (register args) + 8 (alignment)
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    retq

.size mm3, .-mm3
