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
    sub $80, %rsp                // 48 (pushes) + 80 = 128 bytes, 16-byte aligned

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

    // num_chunks = (n-2) / 4, remainder = (n-2) % 4
    xor %rdx, %rdx
    mov $4, %rcx
    div %rcx
    mov %rax, 8(%rsp)            // num_chunks
    mov %rdx, 16(%rsp)           // remainder

    // vector_byte_limit = num_chunks * 32 (will be adjusted per pass)
    imul $32, %rax, %rax
    mov %rax, 32(%rsp)           // vector_byte_limit

    // ===== LOAD CONSTANTS =====
    vbroadcastsd const_0_125(%rip), %ymm0
    vbroadcastsd const_0_25(%rip),  %ymm1

    // ===== MAIN TSTEPS LOOP =====
.Ltsteps_loop:

    // ============================================================
    // HALF-STEP 1: src = A (%r14), dst = B (%r15)
    // ============================================================
    mov %r14, %rsi               // src base
    mov %r15, %rdi               // dst base

    // ----- Initialize i-loop -----
    mov %rsi, %rbp
    add 56(%rsp), %rbp           // src_i_base = src + stride_i (i=1)

    mov %rdi, %rax
    add 56(%rsp), %rax
    mov %rax, 24(%rsp)           // dst_i_base = dst + stride_i

    mov 0(%rsp), %rbx            // i counter = n_minus_2

.L_i_loop_1:
    // ----- Neighbor plane bases for current i -----
    mov %rbp, %rax
    sub 56(%rsp), %rax           // %rax = src_im1_i_base (i-1 plane)
    mov %rbp, %rcx
    add 56(%rsp), %rcx           // %rcx = src_ip1_i_base (i+1 plane)

    // ----- Initialize j=1 column bases -----
    mov %rbp, %rax
    add 64(%rsp), %rax           // + stride_j
    add $8, %rax                 // + 8 (k=1)  -> src_cur_base

    mov %rax, %rcx
    sub 56(%rsp), %rcx           // src_im1_base = src_cur_base - stride_i

    mov %rax, %rdx
    add 56(%rsp), %rdx           // src_ip1_base = src_cur_base + stride_i

    lea 8(%rbp), %rsi            // src_jm1_base = src_i_base + 8

    mov %rax, %rdi
    add 64(%rsp), %rdi           // src_jp1_base = src_cur_base + stride_j

    mov 24(%rsp), %r11
    add 64(%rsp), %r11
    add $8, %r11                 // dst_cur_base = dst_i_base + stride_j + 8

    mov 0(%rsp), %r10
    mov %r10, 40(%rsp)           // j counter = n_minus_2

.L_j_loop_1:
    // ----- Vectorized k loop -----
    mov 8(%rsp), %r8             // num_chunks
    mov 16(%rsp), %r9            // remainder
    test %r9, %r9
    jz .L_vec_adjust_1
    jmp .L_vec_ready_1

.L_vec_adjust_1:
    test %r8, %r8
    jz .L_no_vec_1
    dec %r8                      // num_chunks - 1 when remainder==0

.L_vec_ready_1:
    imul $32, %r8, %r8
    mov %r8, 32(%rsp)            // adjusted vector_byte_limit

.L_no_vec_1:
    xor %r10, %r10               // byte offset = 0
    mov 32(%rsp), %r8            // limit
    test %r8, %r8
    jz .L_scalar_1

.L_k_vec_loop_1:
    vmovupd (%rax, %r10), %ymm2          // center
    vmovupd -8(%rax, %r10), %ymm3        // left (k-1)
    vmovupd 8(%rax, %r10), %ymm4         // right (k+1)
    vmovupd (%rcx, %r10), %ymm5          // im1
    vmovupd (%rdx, %r10), %ymm6          // ip1
    vmovupd (%rsi, %r10), %ymm7          // jm1
    vmovupd (%rdi, %r10), %ymm8          // jp1

    vaddpd %ymm6, %ymm5, %ymm5
    vaddpd %ymm7, %ymm5, %ymm5
    vaddpd %ymm8, %ymm5, %ymm5
    vaddpd %ymm3, %ymm5, %ymm5
    vaddpd %ymm4, %ymm5, %ymm5

    vmulpd %ymm0, %ymm5, %ymm5           // *0.125
    vmulpd %ymm1, %ymm2, %ymm2           // center*0.25
    vaddpd %ymm2, %ymm5, %ymm5

    vmovupd %ymm5, (%r11, %r10)

    add $32, %r10
    cmp %r8, %r10
    jne .L_k_vec_loop_1

    mov 56(%rsp), %r8            // restore stride_i in %r8 (used later for i-loop advance)

    // ----- Scalar remainder (unrolled, 0-4 elements) -----
.L_scalar_1:
    mov 16(%rsp), %al            // remainder
    test %al, %al
    jz .L_scalar_done_1

    // Element 0
    vmovsd (%rax, %r10), %xmm2
    vmovsd -8(%rax, %r10), %xmm3
    vmovsd 8(%rax, %r10), %xmm4
    vmovsd (%rcx, %r10), %xmm5
    vmovsd (%rdx, %r10), %xmm6
    vmovsd (%rsi, %r10), %xmm7
    vmovsd (%rdi, %r10), %xmm8
    vaddsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm7, %xmm5, %xmm5
    vaddsd %xmm8, %xmm5, %xmm5
    vaddsd %xmm3, %xmm5, %xmm5
    vaddsd %xmm4, %xmm5, %xmm5
    vmulsd %xmm0, %xmm5, %xmm5
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm5, %xmm5
    vmovsd %xmm5, (%r11, %r10)
    add $8, %r10

    cmpb $1, 16(%rsp)
    je .L_scalar_done_1

    // Element 1
    vmovsd (%rax, %r10), %xmm2
    vmovsd -8(%rax, %r10), %xmm3
    vmovsd 8(%rax, %r10), %xmm4
    vmovsd (%rcx, %r10), %xmm5
    vmovsd (%rdx, %r10), %xmm6
    vmovsd (%rsi, %r10), %xmm7
    vmovsd (%rdi, %r10), %xmm8
    vaddsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm7, %xmm5, %xmm5
    vaddsd %xmm8, %xmm5, %xmm5
    vaddsd %xmm3, %xmm5, %xmm5
    vaddsd %xmm4, %xmm5, %xmm5
    vmulsd %xmm0, %xmm5, %xmm5
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm5, %xmm5
    vmovsd %xmm5, (%r11, %r10)
    add $8, %r10

    cmpb $2, 16(%rsp)
    je .L_scalar_done_1

    // Element 2
    vmovsd (%rax, %r10), %xmm2
    vmovsd -8(%rax, %r10), %xmm3
    vmovsd 8(%rax, %r10), %xmm4
    vmovsd (%rcx, %r10), %xmm5
    vmovsd (%rdx, %r10), %xmm6
    vmovsd (%rsi, %r10), %xmm7
    vmovsd (%rdi, %r10), %xmm8
    vaddsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm7, %xmm5, %xmm5
    vaddsd %xmm8, %xmm5, %xmm5
    vaddsd %xmm3, %xmm5, %xmm5
    vaddsd %xmm4, %xmm5, %xmm5
    vmulsd %xmm0, %xmm5, %xmm5
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm5, %xmm5
    vmovsd %xmm5, (%r11, %r10)
    add $8, %r10

    cmpb $3, 16(%rsp)
    je .L_scalar_done_1

    // Element 3 (remainder=4 case when original remainder=0 and num_chunks>0)
    vmovsd (%rax, %r10), %xmm2
    vmovsd -8(%rax, %r10), %xmm3
    vmovsd 8(%rax, %r10), %xmm4
    vmovsd (%rcx, %r10), %xmm5
    vmovsd (%rdx, %r10), %xmm6
    vmovsd (%rsi, %r10), %xmm7
    vmovsd (%rdi, %r10), %xmm8
    vaddsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm7, %xmm5, %xmm5
    vaddsd %xmm8, %xmm5, %xmm5
    vaddsd %xmm3, %xmm5, %xmm5
    vaddsd %xmm4, %xmm5, %xmm5
    vmulsd %xmm0, %xmm5, %xmm5
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm5, %xmm5
    vmovsd %xmm5, (%r11, %r10)
    add $8, %r10

.L_scalar_done_1:
    // ----- Advance j bases -----
    add 64(%rsp), %rax
    add 64(%rsp), %rcx
    add 64(%rsp), %rdx
    add 64(%rsp), %rsi
    add 64(%rsp), %rdi
    add 64(%rsp), %r11

    decq 40(%rsp)
    jnz .L_j_loop_1

    // ----- Advance i bases -----
    add 56(%rsp), %rbp
    mov 56(%rsp), %rax
    add %rax, 24(%rsp)

    dec %rbx
    jnz .L_i_loop_1

    // ============================================================
    // HALF-STEP 2: src = B (%r15), dst = A (%r14)
    // ============================================================
    mov %r15, %rsi               // src base
    mov %r14, %rdi               // dst base

    // ----- Initialize i-loop -----
    mov %rsi, %rbp
    add 56(%rsp), %rbp           // src_i_base = src + stride_i (i=1)

    mov %rdi, %rax
    add 56(%rsp), %rax
    mov %rax, 24(%rsp)           // dst_i_base = dst + stride_i

    mov 0(%rsp), %rbx            // i counter = n_minus_2

.L_i_loop_2:
    // ----- Neighbor plane bases for current i -----
    mov %rbp, %rax
    sub 56(%rsp), %rax           // %rax = src_im1_i_base (i-1 plane)
    mov %rbp, %rcx
    add 56(%rsp), %rcx           // %rcx = src_ip1_i_base (i+1 plane)

    // ----- Initialize j=1 column bases -----
    mov %rbp, %rax
    add 64(%rsp), %rax
    add $8, %rax                 // src_cur_base

    mov %rax, %rcx
    sub 56(%rsp), %rcx           // src_im1_base

    mov %rax, %rdx
    add 56(%rsp), %rdx           // src_ip1_base

    lea 8(%rbp), %rsi            // src_jm1_base

    mov %rax, %rdi
    add 64(%rsp), %rdi           // src_jp1_base

    mov 24(%rsp), %r11
    add 64(%rsp), %r11
    add $8, %r11                 // dst_cur_base

    mov 0(%rsp), %r10
    mov %r10, 40(%rsp)           // j counter

.L_j_loop_2:
    // ----- Vectorized k loop -----
    mov 8(%rsp), %r8             // num_chunks
    mov 16(%rsp), %r9            // remainder
    test %r9, %r9
    jz .L_vec_adjust_2
    jmp .L_vec_ready_2

.L_vec_adjust_2:
    test %r8, %r8
    jz .L_no_vec_2
    dec %r8

.L_vec_ready_2:
    imul $32, %r8, %r8
    mov %r8, 32(%rsp)

.L_no_vec_2:
    xor %r10, %r10
    mov 32(%rsp), %r8
    test %r8, %r8
    jz .L_scalar_2

.L_k_vec_loop_2:
    vmovupd (%rax, %r10), %ymm2
    vmovupd -8(%rax, %r10), %ymm3
    vmovupd 8(%rax, %r10), %ymm4
    vmovupd (%rcx, %r10), %ymm5
    vmovupd (%rdx, %r10), %ymm6
    vmovupd (%rsi, %r10), %ymm7
    vmovupd (%rdi, %r10), %ymm8

    vaddpd %ymm6, %ymm5, %ymm5
    vaddpd %ymm7, %ymm5, %ymm5
    vaddpd %ymm8, %ymm5, %ymm5
    vaddpd %ymm3, %ymm5, %ymm5
    vaddpd %ymm4, %ymm5, %ymm5

    vmulpd %ymm0, %ymm5, %ymm5
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm5, %ymm5

    vmovupd %ymm5, (%r11, %r10)

    add $32, %r10
    cmp %r8, %r10
    jne .L_k_vec_loop_2

    mov 56(%rsp), %r8

    // ----- Scalar remainder (unrolled) -----
.L_scalar_2:
    mov 16(%rsp), %al
    test %al, %al
    jz .L_scalar_done_2

    vmovsd (%rax, %r10), %xmm2
    vmovsd -8(%rax, %r10), %xmm3
    vmovsd 8(%rax, %r10), %xmm4
    vmovsd (%rcx, %r10), %xmm5
    vmovsd (%rdx, %r10), %xmm6
    vmovsd (%rsi, %r10), %xmm7
    vmovsd (%rdi, %r10), %xmm8
    vaddsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm7, %xmm5, %xmm5
    vaddsd %xmm8, %xmm5, %xmm5
    vaddsd %xmm3, %xmm5, %xmm5
    vaddsd %xmm4, %xmm5, %xmm5
    vmulsd %xmm0, %xmm5, %xmm5
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm5, %xmm5
    vmovsd %xmm5, (%r11, %r10)
    add $8, %r10

    cmpb $1, 16(%rsp)
    je .L_scalar_done_2

    vmovsd (%rax, %r10), %xmm2
    vmovsd -8(%rax, %r10), %xmm3
    vmovsd 8(%rax, %r10), %xmm4
    vmovsd (%rcx, %r10), %xmm5
    vmovsd (%rdx, %r10), %xmm6
    vmovsd (%rsi, %r10), %xmm7
    vmovsd (%rdi, %r10), %xmm8
    vaddsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm7, %xmm5, %xmm5
    vaddsd %xmm8, %xmm5, %xmm5
    vaddsd %xmm3, %xmm5, %xmm5
    vaddsd %xmm4, %xmm5, %xmm5
    vmulsd %xmm0, %xmm5, %xmm5
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm5, %xmm5
    vmovsd %xmm5, (%r11, %r10)
    add $8, %r10

    cmpb $2, 16(%rsp)
    je .L_scalar_done_2

    vmovsd (%rax, %r10), %xmm2
    vmovsd -8(%rax, %r10), %xmm3
    vmovsd 8(%rax, %r10), %xmm4
    vmovsd (%rcx, %r10), %xmm5
    vmovsd (%rdx, %r10), %xmm6
    vmovsd (%rsi, %r10), %xmm7
    vmovsd (%rdi, %r10), %xmm8
    vaddsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm7, %xmm5, %xmm5
    vaddsd %xmm8, %xmm5, %xmm5
    vaddsd %xmm3, %xmm5, %xmm5
    vaddsd %xmm4, %xmm5, %xmm5
    vmulsd %xmm0, %xmm5, %xmm5
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm5, %xmm5
    vmovsd %xmm5, (%r11, %r10)
    add $8, %r10

    cmpb $3, 16(%rsp)
    je .L_scalar_done_2

    vmovsd (%rax, %r10), %xmm2
    vmovsd -8(%rax, %r10), %xmm3
    vmovsd 8(%rax, %r10), %xmm4
    vmovsd (%rcx, %r10), %xmm5
    vmovsd (%rdx, %r10), %xmm6
    vmovsd (%rsi, %r10), %xmm7
    vmovsd (%rdi, %r10), %xmm8
    vaddsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm7, %xmm5, %xmm5
    vaddsd %xmm8, %xmm5, %xmm5
    vaddsd %xmm3, %xmm5, %xmm5
    vaddsd %xmm4, %xmm5, %xmm5
    vmulsd %xmm0, %xmm5, %xmm5
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm5, %xmm5
    vmovsd %xmm5, (%r11, %r10)
    add $8, %r10

.L_scalar_done_2:
    // ----- Advance j bases -----
    add 64(%rsp), %rax
    add 64(%rsp), %rcx
    add 64(%rsp), %rdx
    add 64(%rsp), %rsi
    add 64(%rsp), %rdi
    add 64(%rsp), %r11

    decq 40(%rsp)
    jnz .L_j_loop_2

    // ----- Advance i bases -----
    add 56(%rsp), %rbp
    mov 56(%rsp), %rax
    add %rax, 24(%rsp)

    dec %rbx
    jnz .L_i_loop_2

    // ===== End of two half-steps =====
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

.size heat3d, .-heat3d
