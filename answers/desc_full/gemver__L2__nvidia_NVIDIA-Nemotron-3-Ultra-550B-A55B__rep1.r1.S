.section .text
.globl gemver
.type gemver, @function
gemver:
    // Prologue: save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Load stack arguments: w, x, y, z
    // After 5 pushes: saved regs at 0-31(%rsp), ret addr at 40(%rsp), args at 48,56,64,72(%rsp)
    movq 48(%rsp), %r10    // w
    movq 56(%rsp), %r11    // x
    movq 64(%rsp), %r14    // y
    movq 72(%rsp), %r15    // z

    // Registers:
    // RDI = n, RSI = A, RDX = u1, RCX = v1, R8 = u2, R9 = v2
    // R10 = w, R11 = x, R14 = y, R15 = z
    // RBX, R12, R13 free for temporaries

    // Save alpha and beta in XMM6, XMM7
    movsd %xmm0, %xmm6    // alpha
    movsd %xmm1, %xmm7    // beta

    // Precompute n8 = n * 8 (bytes per row)
    movq %rdi, %r12
    shlq $3, %r12          // R12 = n * 8

    // Vector loop limit (largest multiple of 4 <= n)
    movq %rdi, %r13
    andq $-4, %r13         // R13 = n_vec_limit

    // ============================================================
    // Step 1: A = A + u1*v1^T + u2*v2^T
    // ============================================================
    movq %rsi, %rbx        // row_ptr = A
    xorq %rax, %rax        // i = 0

.L_step1_outer:
    // Load u1[i] and u2[i], broadcast to YMM
    movsd (%rdx, %rax, 8), %xmm2    // u1[i]
    movsd (%r8, %rax, 8), %xmm3     // u2[i]
    vbroadcastsd %xmm2, %ymm2
    vbroadcastsd %xmm3, %ymm3

    // Inner loop over j (columns) with step 4
    xorq %rcx, %rcx        // j = 0

.L_step1_inner_vec:
    // Load v1[j:j+3], v2[j:j+3]
    vmovupd (%rcx, %rcx, 8), %ymm4   // v1 - wait, base is v1 pointer
    vmovupd (%r9, %rcx, 8), %ymm5    // v2
    // Load A[row_ptr + j]
    vmovupd (%rbx, %rcx, 8), %ymm6   // A row
    // Compute u1*v1 + u2*v2
    vmulpd %ymm4, %ymm2, %ymm4       // ymm4 = u1*v1
    vmulpd %ymm5, %ymm3, %ymm5       // ymm5 = u2*v2
    vaddpd %ymm4, %ymm6, %ymm6       // ymm6 = A + u1*v1
    vaddpd %ymm5, %ymm6, %ymm6       // ymm6 += u2*v2
    // Store back to A
    vmovupd %ymm6, (%rbx, %rcx, 8)

    addq $4, %rcx
    cmpq %r13, %rcx
    jl .L_step1_inner_vec

    // Remainder loop for j (if n % 4 != 0)
    cmpq %rdi, %rcx
    jge .L_step1_outer_next
.L_step1_inner_scalar:
    movsd (%rcx, %rcx, 8), %xmm4     // v1[j] - wrong base
    movsd (%r9, %rcx, 8), %xmm5      // v2[j]
    movsd (%rbx, %rcx, 8), %xmm6     // A[i,j]
    mulsd %xmm2, %xmm4               // xmm4 = u1[i]*v1[j]
    mulsd %xmm3, %xmm5               // xmm5 = u2[i]*v2[j]
    addsd %xmm4, %xmm6
    addsd %xmm5, %xmm6
    movsd %xmm6, (%rbx, %rcx, 8)
    addq $1, %rcx
    cmpq %rdi, %rcx
    jl .L_step1_inner_scalar

.L_step1_outer_next:
    addq $1, %rax
    addq %r12, %rbx        // row_ptr += n*8
    cmpq %rdi, %rax
    jl .L_step1_outer

    // ============================================================
    // Step 2: x = x + beta * A^T * y + z
    // First: x = x + z (vector add)
    // ============================================================
    xorq %rax, %rax        // i = 0
.L_step2_x_add_z_vec:
    vmovupd (%r11, %rax, 8), %ymm0   // x[i:i+3]
    vmovupd (%r15, %rax, 8), %ymm1   // z[i:i+3]
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11, %rax, 8)
    addq $4, %rax
    cmpq %r13, %rax
    jl .L_step2_x_add_z_vec

    // Remainder for x += z
    cmpq %rdi, %rax
    jge .L_step2_x_add_z_done
.L_step2_x_add_z_scalar:
    movsd (%r11, %rax, 8), %xmm0
    movsd (%r15, %rax, 8), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r11, %rax, 8)
    addq $1, %rax
    cmpq %rdi, %rax
    jl .L_step2_x_add_z_scalar

.L_step2_x_add_z_done:
    // Now accumulate beta * A^T * y into x
    // Loop over rows j (0 to n-1)
    movq %rsi, %rbx        // row_ptr = A
    xorq %rax, %rax        // j = 0

.L_step2_outer:
    // Load y[j]
    movsd (%r14, %rax, 8), %xmm5    // y[j]
    // Multiply by beta (in XMM7)
    mulsd %xmm7, %xmm5              // xmm5 = beta * y[j]
    // Broadcast to YMM
    vbroadcastsd %xmm5, %ymm5

    // Inner loop over i (columns) step 4
    xorq %rcx, %rcx        // i = 0
.L_step2_inner_vec:
    // Load A[row_ptr + i] (this is A[j][i])
    vmovupd (%rbx, %rcx, 8), %ymm0
    // Load x[i]
    vmovupd (%r11, %rcx, 8), %ymm1
    // Multiply A * beta_y and add to x
    vmulpd %ymm5, %ymm0, %ymm0
    vaddpd %ymm0, %ymm1, %ymm1
    // Store x[i]
    vmovupd %ymm1, (%r11, %rcx, 8)

    addq $4, %rcx
    cmpq %r13, %rcx
    jl .L_step2_inner_vec

    // Remainder scalar loop for i
    cmpq %rdi, %rcx
    jge .L_step2_outer_next
.L_step2_inner_scalar:
    movsd (%rbx, %rcx, 8), %xmm0     // A[j,i]
    movsd (%r11, %rcx, 8), %xmm1     // x[i]
    mulsd %xmm5, %xmm0               // xmm0 = beta_y * A[j,i]
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r11, %rcx, 8)
    addq $1, %rcx
    cmpq %rdi, %rcx
    jl .L_step2_inner_scalar

.L_step2_outer_next:
    addq $1, %rax
    addq %r12, %rbx        // row_ptr += n*8
    cmpq %rdi, %rax
    jl .L_step2_outer

    // ============================================================
    // Step 3: w = w + alpha * A * x
    // ============================================================
    // Alpha is in XMM6
    movq %rsi, %rbx        // row_ptr = A
    xorq %rax, %rax        // i = 0

.L_step3_outer:
    // Initialize vector accumulator (YMM0) and scalar remainder accumulator (XMM3) to zero
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %xmm3, %xmm3, %xmm3

    // Inner loop over j step 4
    xorq %rcx, %rcx        // j = 0
.L_step3_inner_vec:
    // Load A[row_ptr + j]
    vmovupd (%rbx, %rcx, 8), %ymm1
    // Load x[j]
    vmovupd (%r11, %rcx, 8), %ymm2
    // Multiply and accumulate
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    addq $4, %rcx
    cmpq %r13, %rcx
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
    // Combine scalar remainder into vector accumulator
    vmovsd %xmm3, %xmm4
    vbroadcastsd %xmm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0

    // Horizontal sum of YMM0 (4 doubles)
    vhaddpd %ymm0, %ymm0, %ymm0           // ymm0 = [s0, s1, s0, s1] where s0=a0+a1, s1=a2+a3
    vextractf128 $0, %ymm0, %xmm0         // xmm0 = [s0, s1]
    vhaddpd %xmm0, %xmm0, %xmm0           // xmm0 = [s0+s1, s0+s1]
    vmovsd %xmm0, %xmm4                   // xmm4 = sum

    // Multiply by alpha (XMM6)
    mulsd %xmm6, %xmm4

    // Add to w[i]
    movsd (%r10, %rax, 8), %xmm5          // w[i]
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r10, %rax, 8)

    // Next row
    addq $1, %rax
    addq %r12, %rbx        // row_ptr += n*8
    cmpq %rdi, %rax
    jl .L_step3_outer

    // Epilogue: restore callee-saved registers and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size gemver, .-gemver
