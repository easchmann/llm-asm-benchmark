.section .rodata
.align 32
const_0_125:
    .double 0.125
const_0_25:
    .double 0.25

.section .text
.globl heat3d
.type heat3d, @function

heat3d:
    // ===== PROLOGUE =====
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $80, %rsp                // 48 (pushes) + 80 = 128 bytes, 32-byte aligned

    // ===== SAVE ARGUMENTS =====
    mov %rdi, %r12               // tsteps
    mov %rsi, %r13               // n
    mov %rdx, %r14               // A
    mov %rcx, %r15               // B

    // Early exit if tsteps == 0 or n < 3
    test %r12, %r12
    jz .Lend
    cmp $3, %r13
    jl .Lend

    // ===== COMPUTE STRIDES =====
    mov %r13, %rax               // n
    imul $8, %rax                // n*8
    mov %rax, %r9                // stride_j = n*8 (bytes per j-column)
    imul %r13, %rax              // n*n*8
    mov %rax, %r8                // stride_i = n*n*8 (bytes per i-plane)

    // Save strides on stack
    mov %r8, 56(%rsp)            // stride_i
    mov %r9, 64(%rsp)            // stride_j

    // ===== LOOP BOUNDS =====
    lea -2(%r13), %rax           // n-2
    mov %rax, 0(%rsp)            // n_minus_2
    mov %rax, %rbx               // also in rbx for i-loop counter

    // num_chunks = (n-2) / 4, remainder = (n-2) % 4
    xor %rdx, %rdx
    mov $4, %rcx
    div %rcx
    mov %rax, 8(%rsp)            // num_chunks
    mov %rdx, 16(%rsp)           // remainder

    // vector_byte_limit = num_chunks * 32
    imul $32, %rax, %rax
    mov %rax, 32(%rsp)           // vector_byte_limit

    // ===== LOAD CONSTANTS =====
    vbroadcastsd const_0_125(%rip), %ymm0
    vbroadcastsd const_0_25(%rip),  %ymm1

    // ===== MAIN TSTEPS LOOP =====
.Ltsteps_loop:
    // ---- Half-step 1: A -> B ----
    mov %r14, %rsi               // src = A
    mov %r15, %rdi               // dst = B
    call .Ldo_pass

    // ---- Half-step 2: B -> A ----
    mov %r15, %rsi               // src = B
    mov %r14, %rdi               // dst = A
    call .Ldo_pass

    dec %r12
    jnz .Ltsteps_loop

.Lend:
    add $80, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

// ===== DO_PASS: ONE HALF-STEP (src -> dst) =====
// Input: %rsi = src base, %rdi = dst base
// Uses stack slots set up by caller
// Clobbers: %rax, %rbx, %rcx, %rdx, %rbp, %r8, %r9, %r10, %r11, %rsi, %rdi, ymm0-8, xmm0-8
// Preserves: %r12, %r13, %r14, %r15, %rsp
.type .Ldo_pass, @function
.Ldo_pass:
    // ----- Initialize i-loop -----
    // src_i_base = src + stride_i (i=1)
    mov %rsi, %rbp
    add 56(%rsp), %rbp           // stride_i

    // dst_i_base = dst + stride_i
    mov %rdi, %rax
    add 56(%rsp), %rax
    mov %rax, 24(%rsp)           // save dst_i_base

    // i counter = n_minus_2
    mov 0(%rsp), %rbx

.L_i_loop:
    // ----- Neighbor plane bases for current i -----
    mov %rbp, %rax
    sub 56(%rsp), %rax           // %rax = src_im1_i_base (i-1 plane)
    mov %rbp, %rcx
    add 56(%rsp), %rcx           // %rcx = src_ip1_i_base (i+1 plane)

    // ----- Initialize j=1 column bases -----
    // src_cur_base = src_i_base + stride_j + 8
    mov %rbp, %rax
    add 64(%rsp), %rax           // + stride_j
    add $8, %rax                 // + 8 (k=1)

    // src_im1_base = src_cur_base - stride_i
    mov %rax, %rcx
    sub 56(%rsp), %rcx

    // src_ip1_base = src_cur_base + stride_i
    mov %rax, %rdx
    add 56(%rsp), %rdx

    // src_jm1_base = src_i_base + 8 (j-1, same i-plane)
    lea 8(%rbp), %rsi

    // src_jp1_base = src_cur_base + stride_j
    mov %rax, %rdi
    add 64(%rsp), %rdi

    // dst_cur_base = dst_i_base + stride_j + 8
    mov 24(%rsp), %r11
    add 64(%rsp), %r11
    add $8, %r11

    // j counter = n_minus_2
    mov 0(%rsp), %r10
    mov %r10, 40(%rsp)

.L_j_loop:
    // ----- Vectorized k loop -----
    // Determine vector iteration count:
    // If remainder == 0, we do (num_chunks - 1) vector iterations to avoid reading k+1 past boundary
    // Else we do num_chunks vector iterations
    mov 8(%rsp), %r8             // num_chunks
    mov 16(%rsp), %r9            // remainder
    test %r9, %r9
    jz .L_vector_limit_adjust
    // remainder > 0: use num_chunks as is
    jmp .L_vector_limit_ready

.L_vector_limit_adjust:
    // remainder == 0: subtract 1 from num_chunks (if num_chunks > 0)
    test %r8, %r8
    jz .L_no_vector_work         // n_minus_2 < 4, no vector work
    dec %r8                      // num_chunks - 1

.L_vector_limit_ready:
    // vector_byte_limit = r8 * 32
    imul $32, %r8, %r8
    mov %r8, 32(%rsp)            // save adjusted limit

.L_no_vector_work:
    // Vector loop
    xor %r10, %r10               // byte offset = 0
    mov 32(%rsp), %r8            // vector_byte_limit (in %r8)
    test %r8, %r8
    jz .L_scalar_loop

.L_k_vector_loop:
    // Load 7 vectors (4 doubles each)
    vmovupd (%rax, %r10), %ymm2          // center
    vmovupd -8(%rax, %r10), %ymm3        // left (k-1)
    vmovupd 8(%rax, %r10), %ymm4         // right (k+1)
    vmovupd (%rcx, %r10), %ymm5          // im1
    vmovupd (%rdx, %r10), %ymm6          // ip1
    vmovupd (%rsi, %r10), %ymm7          // jm1
    vmovupd (%rdi, %r10), %ymm8          // jp1

    // sum = im1 + ip1 + jm1 + jp1 + left + right
    vaddpd %ymm6, %ymm5, %ymm5
    vaddpd %ymm7, %ymm5, %ymm5
    vaddpd %ymm8, %ymm5, %ymm5
    vaddpd %ymm3, %ymm5, %ymm5
    vaddpd %ymm4, %ymm5, %ymm5

    // tmp = sum * 0.125
    vmulpd %ymm0, %ymm5, %ymm5
    // center_part = center * 0.25
    vmulpd %ymm1, %ymm2, %ymm2
    // dst = tmp + center_part
    vaddpd %ymm2, %ymm5, %ymm5

    // Store result
    vmovupd %ymm5, (%r11, %r10)

    // Next chunk
    add $32, %r10
    cmp %r8, %r10
    jne .L_k_vector_loop

    // Restore stride_i in %r8 (we used %r8 for limit)
    mov 56(%rsp), %r8

    // ----- Scalar remainder loop -----
    // Handles:
    // - remainder elements (1,2,3) if remainder > 0
    // - last 4 elements if remainder == 0 and num_chunks > 0
.L_scalar_loop:
    mov 16(%rsp), %ecx           // remainder
    test %ecx, %ecx
    jnz .L_scalar_has_remainder

    // remainder == 0: check if we did vector work (num_chunks > 0)
    mov 8(%rsp), %ecx            // original num_chunks
    test %ecx, %ecx
    jz .L_j_advance              // no scalar work either
    mov $4, %ecx                 // process 4 elements

.L_scalar_has_remainder:
    // We have %ecx elements to process (1-4)
    // Save %rcx (src_im1_base) on stack, use %rcx as counter
    mov %rcx, 48(%rsp)           // save src_im1_base
    mov %ecx, %ecx               // zero-extend to 64-bit counter in %rcx

.L_scalar_loop_body:
    // Load 7 scalar doubles
    vmovsd (%rax, %r10), %xmm2          // center
    vmovsd -8(%rax, %r10), %xmm3        // left
    vmovsd 8(%rax, %r10), %xmm4         // right

    // im1: we saved src_im1_base at 48(%rsp), load it to temp reg %r9
    mov 48(%rsp), %r9
    vmovsd (%r9, %r10), %xmm5           // im1

    vmovsd (%rdx, %r10), %xmm6          // ip1
    vmovsd (%rsi, %r10), %xmm7          // jm1
    vmovsd (%rdi, %r10), %xmm8          // jp1

    // Compute scalar stencil
    vaddsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm7, %xmm5, %xmm5
    vaddsd %xmm8, %xmm5, %xmm5
    vaddsd %xmm3, %xmm5, %xmm5
    vaddsd %xmm4, %xmm5, %xmm5

    vmulsd %xmm0, %xmm5, %xmm5          // *0.125
    vmulsd %xmm1, %xmm2, %xmm2          // center*0.25
    vaddsd %xmm2, %xmm5, %xmm5

    vmovsd %xmm5, (%r11, %r10)          // store

    add $8, %r10                        // next element (8 bytes)
    dec %rcx
    jnz .L_scalar_loop_body

    // Restore src_im1_base to %rcx (not strictly needed as we recompute each j)
    // mov 48(%rsp), %rcx

    // ----- Advance j bases -----
.L_j_advance:
    add 64(%rsp), %rax           // src_cur_base += stride_j
    add 64(%rsp), %rcx           // src_im1_base += stride_j
    add 64(%rsp), %rdx           // src_ip1_base += stride_j
    add 64(%rsp), %rsi           // src_jm1_base += stride_j
    add 64(%rsp), %rdi           // src_jp1_base += stride_j
    add 64(%rsp), %r11           // dst_cur_base += stride_j

    dec qword 40(%rsp)           // j counter
    jnz .L_j_loop

    // ----- Advance i bases -----
    add 56(%rsp), %rbp                    // src_i_base += stride_i
    add 56(%rsp), 24(%rsp)                // dst_i_base += stride_i

    dec %rbx
    jnz .L_i_loop

    ret

.size .Ldo_pass, .- .Ldo_pass
.size heat3d, .-heat3d
