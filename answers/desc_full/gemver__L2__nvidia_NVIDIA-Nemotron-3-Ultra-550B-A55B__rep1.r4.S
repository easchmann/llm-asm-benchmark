.section .text
.globl gemver
.type gemver, @function
gemver:
    // Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Allocate 16 bytes on stack for alpha and beta
    subq $16, %rsp
    movsd %xmm0, (%rsp)       // store alpha
    movsd %xmm1, 8(%rsp)      // store beta

    // Load stack arguments: w, x, y, z
    // After 6 pushes (48 bytes) + 16 bytes = 64 bytes subtracted from entry RSP.
    // Entry RSP = current RSP + 64.
    // w at 8(entry RSP) = 72(%rsp)
    // x at 16(entry RSP) = 80(%rsp)
    // y at 24(entry RSP) = 88(%rsp)
    // z at 32(entry RSP) = 96(%rsp)
    movq 72(%rsp), %r10    // w
    movq 80(%rsp), %r11    // x
    movq 88(%rsp), %r8     // y
    movq 96(%rsp), %r9     // z

    // Register assignment:
    // RDI = n
    // RSI = A
    // R12 = u1
    // R13 = v1
    // R14 = u2
    // R15 = v2
    // R10 = w
    // R11 = x
    // R8  = y
    // R9  = z
    // RBP = n8 (n*8)
    // RDX = n_vec_limit (largest multiple of 4 <= n)
    // RBX = row_ptr (used in outer loops)
    // RAX, RCX = loop indices

    movq %rdx, %r12        // u1
    movq %rcx, %r13        // v1
    movq %r8, %r14         // u2
    movq %r9, %r15         // v2

    // Precompute n8 = n * 8 (bytes per row)
    movq %rdi, %rbp
    shlq $3, %rbp          // RBP = n * 8

    // Vector loop limit (largest multiple of 4 <= n)
    movq %rdi, %rdx
    andq $-4, %rdx         // RDX = n_vec_limit

    // ============================================================
    // Step 1: A = A + u1*v1^T + u2*v2^T
    // ============================================================
    movq %rsi, %rbx        // row_ptr = A
    xorq %rax, %rax        // i = 0

.L_step1_outer:
    // Load u1[i] and u2[i], broadcast to YMM
    movsd (%r12, %rax, 8), %xmm2    // u1[i]
    movsd (%r14, %rax, 8), %xmm3    // u2[i]
    vbroadcastsd %xmm2, %ymm2
    vbroadcastsd %xmm3, %ymm3

    // Inner loop over j (columns) with step 4
    xorq %rcx, %rcx        // j = 0
    jmp .L_step1_inner_vec_cond

.L_step1_inner_vec:
    // Load v1[j:j+3], v2[j:j+3]
    vmovupd (%r13, %rcx, 8), %ymm4   // v1
    vmovupd (%r15, %rcx, 8), %ymm5   // v2
    // Load A[row_ptr + j]
    vmovupd (%rbx, %rcx, 8), %ymm0   // A row
    // Compute u1*v1 + u2*v2
    vmulpd %ymm4, %ymm2, %ymm4       // ymm4 = u1*v1
    vmulpd %ymm5, %ymm3, %ymm5       // ymm5 = u2*v2
    vaddpd %ymm4, %ymm0, %ymm0       // ymm0 = A + u1*v1
    vaddpd %ymm5, %ymm0, %ymm0       // ymm0 += u2*v2
    // Store back to A
    vmovupd %ymm0, (%rbx, %rcx, 8)

    addq $4, %rcx
.L_step1_inner_vec_cond:
    cmpq %rdx, %rcx
    jl .L_step1_inner_vec

    // Remainder loop for j (if n % 4 != 0)
    cmpq %rdi, %rcx
    jge .L_step1_outer_next
.L_step1_inner_scalar:
    movsd (%r13, %rcx, 8), %xmm4     // v1[j]
    movsd (%r15, %rcx, 8), %xmm5     // v2[j]
    movsd (%rbx, %rcx, 8), %xmm0     // A[i,j]
    mulsd %xmm2, %xmm4               // xmm4 = u1[i]*v1[j]
    mulsd %xmm3, %xmm5               // xmm5 = u2[i]*v2[j]
    addsd %xmm4, %xmm0
    addsd %xmm5, %xmm0
    movsd %xmm0, (%rbx, %rcx, 8)
    addq $1, %rcx
    cmpq %rdi, %rcx
    jl .L_step1_inner_scalar

.L_step1_outer_next:
    addq $1, %rax
    addq %rbp, %rbx        // row_ptr += n*8
    cmpq %rdi, %rax
    jl .L_step1_outer

    // ============================================================
    // Step 2: x = x + beta * A^T * y + z
    // First: x = x + z (vector add)
    // ============================================================
    xorq %rax, %rax        // i = 0
    jmp .L_step2_x_add_z_vec_cond

.L_step2_x_add_z_vec:
    vmovupd (%r11, %rax, 8), %ymm0   // x[i:i+3]
    vmovupd (%r9, %rax, 8), %ymm1    // z[i:i+3]
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11, %rax, 8)
    addq $4, %rax
.L_step2_x_add_z_vec_cond:
    cmpq %rdx, %rax
    jl .L_step2_x_add_z_vec

    // Remainder for x += z
    cmpq %rdi, %rax
    jge .L_step2_x_add_z_done
.L_step2_x_add_z_scalar:
    movsd (%r11, %rax, 8), %xmm0
    movsd (%r9, %rax, 8), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r11, %rax, 8)
    addq $1, %rax
    cmpq %rdi, %rax
    jl .L_step2_x_add_z_scalar

.L_step2_x_add_z_done:
    // Load beta into XMM5 (caller-saved)
    movsd 8(%rsp), %xmm5    // beta

    // Now accumulate beta * A^T * y into x
    // Loop over rows j (0 to n-1)
    movq %rsi, %rbx        // row_ptr = A
    xorq %rax, %rax        // j = 0

.L_step2_outer:
    // Load y[j]
    movsd (%r8, %rax, 8), %xmm0    // y[j]
    // Multiply by beta
    mulsd %xmm5, %xmm0             // xmm0 = beta * y[j]
    // Broadcast to YMM
    vbroadcastsd %xmm0, %ymm0

    // Inner loop over i (columns) step 4
    xorq %rcx, %rcx        // i = 0
    jmp .L_step2_inner_vec_cond

.L_step2_inner_vec:
    // Load A[row_ptr + i] (this is A[j][i])
    vmovupd (%rbx, %rcx, 8), %ymm1
    // Load x[i]
    vmovupd (%r11, %rcx, 8), %ymm2
    // Multiply A * beta_y and add to x
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    // Store x[i]
    vmovupd %ymm2, (%r11, %rcx, 8)

    addq $4, %rcx
.L_step2_inner_vec_cond:
    cmpq %rdx, %rcx
    jl .L_step2_inner_vec

    // Remainder scalar loop for i
    cmpq %rdi, %rcx
    jge .L_step2_outer_next
.L_step2_inner_scalar:
    movsd (%rbx, %rcx, 8), %xmm1     // A[j,i]
    movsd (%r11, %rcx, 8), %xmm2     // x[i]
    mulsd %xmm0, %xmm1               // xmm1 = beta_y * A[j,i]
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r11, %rcx, 8)
    addq $1, %rcx
    cmpq %rdi, %rcx
    jl .L_step2_inner_scalar

.L_step2_outer_next:
    addq $1, %rax
    addq %rbp, %rbx        // row_ptr += n*8
    cmpq %rdi, %rax
    jl .L_step2_outer

    // ============================================================
    // Step 3: w = w + alpha * A * x
    // ============================================================
    // Load alpha into XMM5
    movsd (%rsp), %xmm5     // alpha

    movq %rsi, %rbx        // row_ptr = A
    xorq %rax, %rax        // i = 0

.L_step3_outer:
    // Initialize vector accumulator (YMM0) and scalar remainder accumulator (XMM3) to zero
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %xmm3, %xmm3, %xmm3

    // Inner loop over j step 4
    xorq %rcx, %rcx        // j = 0
    jmp .L_step3_inner_vec_cond

.L_step3_inner_vec:
    // Load A[row_ptr + j]
    vmovupd (%rbx, %rcx, 8), %ymm1
    // Load x[j]
    vmovupd (%r11, %rcx, 8), %ymm2
    // Multiply and accumulate
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    addq $4, %rcx
.L_step3_inner_vec_cond:
    cmpq %rdx, %rcx
    jl .L_step3_inner_vec

    // Remainder scalar loop for j
    cmpq %rdi, %rcx
    jge .L_step3_hsum
.L_step3_inner_scalar:
    movsd (%rbx, %rcx, 8), %xmm1
    movsd (%r11, %rcx, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm3
    addq $1, %rcx
    cmpq %rdi, %rcx
    jl .L_step3_inner_scalar

.L_step3_hsum:
    // Horizontal sum of YMM0 (4 doubles)
    vhaddpd %ymm0, %ymm0, %ymm0           // ymm0 = [a0+a1, a0+a1, a2+a3, a2+a3]
    vextractf128 $1, %ymm0, %xmm1         // xmm1 = [a2+a3, a2+a3]
    vaddpd %xmm1, %xmm0, %xmm0            // xmm0 = [a0+a1+a2+a3, a0+a1+a2+a3]

    // Add scalar remainder
    addsd %xmm3, %xmm0

    // Multiply by alpha (XMM5)
    mulsd %xmm5, %xmm0

    // Add to w[i]
    movsd (%r10, %rax, 8), %xmm1          // w[i]
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r10, %rax, 8)

    // Next row
    addq $1, %rax
    addq %rbp, %rbx        // row_ptr += n*8
    cmpq %rdi, %rax
    jl .L_step3_outer

    // Epilogue: deallocate alpha/beta, restore callee-saved registers and return
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    vzeroupper
    ret

.size gemver, .-gemver
