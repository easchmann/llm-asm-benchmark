    .text
    .globl mm3
    .type mm3, @function

// Macro to perform matrix multiplication: C = A * B
// Parameters: rows, inner, cols, A, B, C (all GPRs)
// Uses rbx, r12, r13, r14, r15 as call-saved (preserved by caller)
.macro MATMUL rows, inner, cols, A, B, C
    xor rbx, rbx                // i = 0

.Lmatmul_i_\@:
    cmp rbx, \rows
    jge .Lmatmul_done_\@

    // r14 = &A[i][0]
    mov rax, rbx
    imul rax, \inner
    shl rax, 3
    add rax, \A
    mov r14, rax

    // r15 = &C[i][0]
    mov rax, rbx
    imul rax, \cols
    shl rax, 3
    add rax, \C
    mov r15, rax

    xor r12, r12                // j = 0

.Lmatmul_j_\@:
    cmp r12, \cols
    jge .Lmatmul_next_i_\@

    // Check if remaining columns >= 4
    mov rax, \cols
    sub rax, r12
    cmp rax, 4
    jl .Lmatmul_scalar_\@

    // --- Vectorized loop for 4 columns ---
    vxorpd ymm1, ymm1, ymm1     // acc = 0
    xor r13, r13                // k = 0

.Lmatmul_k_vec_\@:
    cmp r13, \inner
    jge .Lmatmul_vec_store_\@

    // broadcast A[i][k]
    mov rax, r13
    shl rax, 3
    vbroadcastsd ymm0, [r14 + rax]

    // load B[k][j..j+3]
    mov rax, r13
    imul rax, \cols
    add rax, r12
    shl rax, 3
    vmovupd ymm2, [\B + rax]

    // acc += a * b
    vmulpd ymm2, ymm0, ymm2
    vaddpd ymm1, ymm1, ymm2

    inc r13
    jmp .Lmatmul_k_vec_\@

.Lmatmul_vec_store_\@:
    mov rax, r12
    shl rax, 3
    vmovupd [r15 + rax], ymm1
    add r12, 4
    jmp .Lmatmul_j_\@

.Lmatmul_scalar_\@:
    // --- Scalar loop for remaining columns ---
.Lmatmul_scalar_loop_\@:
    cmp r12, \cols
    jge .Lmatmul_next_i_\@

    vxorpd xmm1, xmm1, xmm1     // sum = 0
    xor r13, r13                // k = 0

.Lmatmul_k_scalar_\@:
    cmp r13, \inner
    jge .Lmatmul_scalar_store_\@

    // load A[i][k]
    mov rax, r13
    shl rax, 3
    vmovsd xmm0, [r14 + rax]

    // load B[k][j]
    mov rax, r13
    imul rax, \cols
    add rax, r12
    shl rax, 3
    vmovsd xmm2, [\B + rax]

    // sum += a * b
    vmulsd xmm2, xmm0, xmm2
    vaddsd xmm1, xmm1, xmm2

    inc r13
    jmp .Lmatmul_k_scalar_\@

.Lmatmul_scalar_store_\@:
    mov rax, r12
    shl rax, 3
    vmovsd [r15 + rax], xmm1

    inc r12
    jmp .Lmatmul_scalar_loop_\@

.Lmatmul_next_i_\@:
    inc rbx
    jmp .Lmatmul_i_\@

.Lmatmul_done_\@:
.endm

mm3:
    // Save callee-saved registers
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 104               // space for local variables, keep stack aligned

    // Store all arguments in local slots
    mov [rbp-48], rdi   // ni
    mov [rbp-56], rsi   // nj
    mov [rbp-64], rdx   // nk
    mov [rbp-72], rcx   // nl
    mov [rbp-80], r8    // nm
    mov [rbp-88], r9    // E

    mov rax, [rbp+16]
    mov [rbp-96], rax   // A
    mov rax, [rbp+24]
    mov [rbp-104], rax  // B
    mov rax, [rbp+32]
    mov [rbp-112], rax  // F
    mov rax, [rbp+40]
    mov [rbp-120], rax  // C
    mov rax, [rbp+48]
    mov [rbp-128], rax  // D
    mov rax, [rbp+56]
    mov [rbp-136], rax  // G

    // ---- E = A * B ----
    mov rdi, [rbp-48]   // rows = ni
    mov rsi, [rbp-64]   // inner = nk
    mov rdx, [rbp-56]   // cols = nj
    mov rcx, [rbp-96]   // A
    mov r8,  [rbp-104]  // B
    mov r9,  [rbp-88]   // E
    MATMUL rdi, rsi, rdx, rcx, r8, r9

    // ---- F = C * D ----
    mov rdi, [rbp-56]   // rows = nj
    mov rsi, [rbp-80]   // inner = nm
    mov rdx, [rbp-72]   // cols = nl
    mov rcx, [rbp-120]  // C
    mov r8,  [rbp-128]  // D
    mov r9,  [rbp-112]  // F
    MATMUL rdi, rsi, rdx, rcx, r8, r9

    // ---- G = E * F ----
    mov rdi, [rbp-48]   // rows = ni
    mov rsi, [rbp-56]   // inner = nj
    mov rdx, [rbp-72]   // cols = nl
    mov rcx, [rbp-88]   // E
    mov r8,  [rbp-112]  // F
    mov r9,  [rbp-136]  // G
    MATMUL rdi, rsi, rdx, rcx, r8, r9

    // Restore and return
    add rsp, 104
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
    .size mm3, .-mm3
