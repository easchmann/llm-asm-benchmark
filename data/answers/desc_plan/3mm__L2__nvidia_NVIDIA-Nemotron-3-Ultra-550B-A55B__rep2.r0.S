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

    mov     r10, r13            // N
    shr     r10, 2              // R10 = N_vec = N / 4

    mov     rdi, rbp            // RDI = output_row_start = Output
    mov     r9, r15             // R9  = left_row_start = Left
    xor     rax, rax            // RAX = i = 0

.i_loop\@:
    // Zero output row (vector part)
    vxorpd  ymm0, ymm0, ymm0
    mov     rsi, rdi            // RSI = out_vec_ptr
    mov     rdx, r10            // RDX = vector counter
    test    rdx, rdx
    jz      .zero_vec_done\@
.zero_vec_loop\@:
    vmovupd [rsi], ymm0
    add     rsi, 32
    dec     rdx
    jnz     .zero_vec_loop\@
.zero_vec_done\@:

    // Zero output row (scalar remainder)
    mov     rdx, r13
    and     rdx, 3              // RDX = N_rem = N % 4
    test    rdx, rdx
    jz      .zero_scalar_done\@
.zero_scalar_loop\@:
    vmovsd  [rsi], xmm0
    add     rsi, 8
    dec     rdx
    jnz     .zero_scalar_loop\@
.zero_scalar_done\@:

    mov     r8, rbx             // R8 = right_row_base = Right

    xor     rcx, rcx            // RCX = k = 0

.k_loop\@:
    vbroadcastsd ymm1, [r9]     // Broadcast Left[i][k]
    add     r9, 8               // Advance Left element pointer

    mov     rsi, rdi            // RSI = out_vec_ptr = output_row_start
    mov     r11, r8             // R11 = right_vec_ptr = right_row_base

    mov     rdx, r10            // Vector loop counter
    test    rdx, rdx
    jz      .vec_done\@
.vec_loop\@:
    vmovupd ymm2, [r11]                     // Load Right[k][j_vec*4]
    vfmadd231pd ymm2, ymm1, [rsi]           // ymm2 = ymm1 * ymm2 + Output[i][j_vec*4]
    vmovupd [rsi], ymm2                     // Store back
    add     rsi, 32
    add     r11, 32
    dec     rdx
    jnz     .vec_loop\@
.vec_done\@:

    // Scalar remainder for this k
    mov     rdx, r13
    and     rdx, 3              // RDX = N_rem
    test    rdx, rdx
    jz      .scalar_done\@
.scalar_loop\@:
    vmovsd  xmm2, [r11]                     // Load Right[k][j]
    vmulsd  xmm2, xmm1, xmm2                // Multiply by broadcast scalar
    vaddsd  xmm2, xmm2, [rsi]               // Add Output[i][j]
    vmovsd  [rsi], xmm2                     // Store
    add     rsi, 8
    add     r11, 8
    dec     rdx
    jnz     .scalar_loop\@
.scalar_done\@:

    lea     r8, [r8 + r13*8]    // right_row_base += N * 8 (next row of Right)
    inc     rcx
    cmp     rcx, r14
    jl      .k_loop\@

    lea     rdi, [rdi + r13*8]  // output_row_start += N * 8 (next row of Output)
    // r9 already points to start of next Left row (advanced by K*8 in k-loop)
    inc     rax
    cmp     rax, r12
    jl      .i_loop\@
.end_kernel\@:
.endm

mm3:
    // Prologue: save callee-saved registers and set up stack frame
    push    rbx
    push    rbp
    push    r12
    push    r13
    push    r14
    push    r15
    sub     rsp, 8              // 16-byte alignment (6 pushes = 48 bytes, +8 = 56 ≡ 8 mod 16 -> align to 0)
    sub     rsp, 48             // Space for 6 register arguments

    // Store register arguments (first 6) to stack
    mov     [rsp+0],  rdi       // ni
    mov     [rsp+8],  rsi       // nj
    mov     [rsp+16], rdx       // nk
    mov     [rsp+24], rcx       // nl
    mov     [rsp+32], r8        // nm
    mov     [rsp+40], r9        // E

    // Stack arguments (7th-12th) are at fixed offsets from RSP after prologue:
    // Original RSP = current RSP + 104
    // A = [orig+8]  = [rsp+112]
    // B = [orig+16] = [rsp+120]
    // F = [orig+24] = [rsp+128]
    // C = [orig+32] = [rsp+136]
    // D = [orig+40] = [rsp+144]
    // G = [orig+48] = [rsp+152]

    // Kernel 1: E = A * B   (ni x nk) * (nk x nj) -> (ni x nj)
    mov     r12, [rsp+0]    // M = ni
    mov     r13, [rsp+8]    // N = nj
    mov     r14, [rsp+16]   // K = nk
    mov     r15, [rsp+112]  // Left = A
    mov     rbx, [rsp+120]  // Right = B
    mov     rbp, [rsp+40]   // Output = E
    MATMUL_KERNEL

    // Kernel 2: F = C * D   (nj x nm) * (nm x nl) -> (nj x nl)
    mov     r12, [rsp+8]    // M = nj
    mov     r13, [rsp+24]   // N = nl
    mov     r14, [rsp+32]   // K = nm
    mov     r15, [rsp+136]  // Left = C
    mov     rbx, [rsp+144]  // Right = D
    mov     rbp, [rsp+128]  // Output = F
    MATMUL_KERNEL

    // Kernel 3: G = E * F   (ni x nj) * (nj x nl) -> (ni x nl)
    mov     r12, [rsp+0]    // M = ni
    mov     r13, [rsp+24]   // N = nl
    mov     r14, [rsp+8]    // K = nj
    mov     r15, [rsp+40]   // Left = E
    mov     rbx, [rsp+128]  // Right = F
    mov     rbp, [rsp+152]  // Output = G
    MATMUL_KERNEL

    // Epilogue: restore stack and registers
    add     rsp, 56         // 48 (register args) + 8 (alignment)
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbp
    pop     rbx
    ret

.size mm3, .-mm3
