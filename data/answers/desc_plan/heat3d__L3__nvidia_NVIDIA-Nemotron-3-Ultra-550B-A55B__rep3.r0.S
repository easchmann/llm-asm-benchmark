.section .rodata
.align 32
const_0_125:
    .double 0.125
const_0_25:
    .double 0.25

.section .text
.globl heat3d
.type heat3d, @function

.macro DO_PASS
    // Input: %rsi = src array base, %rdi = dst array base
    // Uses: %r8=stride_i, %r9=stride_j, %r10, %r11, %rax, %rcx, %rdx, %rbx, %rbp
    // Stack: 0(%rsp)=n_minus_2, 8(%rsp)=num_chunks, 16(%rsp)=remainder,
    //        24(%rsp)=dst_i_base, 32(%rsp)=vector_byte_limit, 40(%rsp)=j_counter
    // Vector constants in %ymm0 (0.125), %ymm1 (0.25)

    // Initialize i-loop: src_i_base = src + stride_i
    mov %rsi, %rbp
    add %r8, %rbp

    // dst_i_base = dst + stride_i
    mov %rdi, %rax
    add %r8, %rax
    mov %rax, 24(%rsp)           // save dst_i_base

    // i counter = n_minus_2
    mov 0(%rsp), %rbx

1:  // i_loop
    // Neighbor plane bases for current i
    mov %rbp, %rax
    sub %r8, %rax                // %rax = src_im1_i_base (temporary)
    mov %rbp, %rcx
    add %r8, %rcx                // %rcx = src_ip1_i_base (temporary)

    // Initialize j=1 column bases
    lea 8(%rbp, %r9, 1), %rax    // src_cur_base = src_i_base + stride_j + 8
    mov %rax, %rcx
    sub %r8, %rcx                // src_im1_base = src_cur_base - stride_i
    mov %rax, %rdx
    add %r8, %rdx                // src_ip1_base = src_cur_base + stride_i
    lea 8(%rbp), %rsi            // src_jm1_base = src_i_base + 8
    mov %rax, %rdi
    add %r9, %rdi                // src_jp1_base = src_cur_base + stride_j
    mov 24(%rsp), %r11
    add %r9, %r11
    add $8, %r11                 // dst_cur_base = dst_i_base + stride_j + 8

    // j counter = n_minus_2
    mov 0(%rsp), %r10
    mov %r10, 40(%rsp)

2:  // j_loop
    // Vectorized k loop (4 doubles per iteration)
    xor %r10, %r10               // byte offset = 0
3:  // k_vector_loop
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

    vmovupd %ymm5, (%r11, %r10)          // store

    add $32, %r10
    cmp 32(%rsp), %r10
    jne 3b

    // Scalar remainder (0..3 elements)
    mov 16(%rsp), %al
    test %al, %al
    je 4f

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
    je 4f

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
    je 4f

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
    je 4f

    // Element 3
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

4:  // scalar_done
    // Advance j bases by stride_j
    add %r9, %rax
    add %r9, %rcx
    add %r9, %rdx
    add %r9, %rsi
    add %r9, %rdi
    add %r9, %r11

    dec qword 40(%rsp)
    jnz 2b

    // Advance i bases by stride_i
    add %r8, %rbp
    add %r8, 24(%rsp)

    dec %rbx
    jnz 1b
.endm

heat3d:
    // Prologue
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $64, %rsp                // local variables

    // Save arguments
    mov %rdi, %r12               // tsteps
    mov %rsi, %r13               // n
    mov %rdx, %r14               // A
    mov %rcx, %r15               // B

    // Compute strides: stride_j = n*8, stride_i = n*n*8
    mov %r13, %rax
    imul $8, %rax
    mov %rax, %r9                // stride_j
    imul %r13, %rax
    mov %rax, %r8                // stride_i

    // n_minus_2 = n - 2
    lea -2(%r13), %rax
    mov %rax, 0(%rsp)            // stack slot 0: n_minus_2

    // num_chunks = n_minus_2 / 4, remainder = n_minus_2 % 4
    xor %rdx, %rdx
    mov $4, %rcx
    div %rcx
    mov %rax, 8(%rsp)            // num_chunks
    mov %rdx, 16(%rsp)           // remainder
    // vector_byte_limit = num_chunks * 32
    imul $32, %rax, %rax
    mov %rax, 32(%rsp)

    // Load constants
    vbroadcastsd const_0_125(%rip), %ymm0
    vbroadcastsd const_0_25(%rip), %ymm1

    // Main tsteps loop
tsteps_loop:
    // Half-step 1: A -> B
    mov %r14, %rsi               // src = A
    mov %r15, %rdi               // dst = B
    DO_PASS

    // Half-step 2: B -> A
    mov %r15, %rsi               // src = B
    mov %r14, %rdi               // dst = A
    DO_PASS

    dec %r12
    jnz tsteps_loop

    // Epilogue
    add $64, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size heat3d, .-heat3d
