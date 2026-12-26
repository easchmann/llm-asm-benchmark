.section .rodata
.align 32
c_0_125:
    .double 0.125
c_neg6:
    .double -6.0

.section .text
.globl heat3d
.type heat3d, @function
.align 16
heat3d:
    # Prologue: save callee-saved registers
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15

    # Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B
    mov rbx, rsi        # n
    mov r12, rdi        # tsteps
    mov r13, rdx        # A (src initially)
    mov r14, rcx        # B (dst initially)

    # Compute strides in bytes
    mov rax, rbx
    imul rax, rbx       # n*n
    shl rax, 3          # *8
    mov r10, rax        # stride_i_bytes
    mov rax, rbx
    shl rax, 3          # n*8
    mov r11, rax        # stride_j_bytes

    # Broadcast constants
    vpbroadcastsd ymm0, [rel c_0_125]
    vpbroadcastsd ymm1, [rel c_neg6]

    # Half-step loop counter = 2 * tsteps
    shl r12, 1

.half_step_loop:
    # Kernel: update dst from src
    # r13 = src base, r14 = dst base
    # r10 = stride_i_bytes, r11 = stride_j_bytes
    # rbx = n

    mov r8, rbx
    sub r8, 2            # r8 = n_interior (i loop counter)

    # Initialize i-plane bases (i=1)
    mov r15, r13
    add r15, r10         # src_i_base
    mov rbp, r14
    add rbp, r10         # dst_i_base

.i_loop:
    # Initialize j-line bases (j=1)
    mov rsi, r15
    add rsi, r11         # src_j_base
    mov rdi, rbp
    add rdi, r11         # dst_j_base
    mov r9, r8           # j loop counter = n_interior

.j_loop:
    # Compute vector count and remainder for this line
    mov rcx, r8
    shr rcx, 2           # rcx = vec_count
    mov rdx, r8
    and rdx, 3           # rdx = remainder

    mov rax, 8           # k_offset_bytes = 8 (k=1)
    test rcx, rcx
    jz .k_scalar_start

.k_vec_loop:
    # Load seven vectors: km1, k, kp1, im1, ip1, jm1, jp1
    vmovupd ymm2, [rsi + rax - 8]      # km1
    vmovupd ymm3, [rsi + rax]          # k
    vmovupd ymm4, [rsi + rax + 8]      # kp1
    vmovupd ymm5, [rsi - r10 + rax]    # im1
    vmovupd ymm6, [rsi + r10 + rax]    # ip1
    vmovupd ymm7, [rsi - r11 + rax]    # jm1
    vmovupd ymm8, [rsi + r11 + rax]    # jp1

    # sum_neighbors = im1 + ip1 + jm1 + jp1 + km1 + kp1
    vaddpd ymm9, ymm5, ymm6
    vaddpd ymm9, ymm9, ymm7
    vaddpd ymm9, ymm9, ymm8
    vaddpd ymm9, ymm9, ymm2
    vaddpd ymm9, ymm9, ymm4

    # tmp = center * (-6.0) + sum_neighbors
    vmulpd ymm10, ymm3, ymm1
    vaddpd ymm10, ymm10, ymm9

    # tmp *= 0.125
    vmulpd ymm10, ymm10, ymm0

    # result = center + tmp
    vaddpd ymm10, ymm10, ymm3

    # Store result
    vmovupd [rdi + rax], ymm10

    add rax, 32           # advance by 4 doubles (32 bytes)
    dec rcx
    jnz .k_vec_loop

.k_scalar_start:
    test rdx, rdx
    jz .j_loop_next

.k_scalar_loop:
    # Scalar version for remainder elements
    vmovsd xmm2, [rsi + rax - 8]
    vmovsd xmm3, [rsi + rax]
    vmovsd xmm4, [rsi + rax + 8]
    vmovsd xmm5, [rsi - r10 + rax]
    vmovsd xmm6, [rsi + r10 + rax]
    vmovsd xmm7, [rsi - r11 + rax]
    vmovsd xmm8, [rsi + r11 + rax]

    vaddsd xmm9, xmm5, xmm6
    vaddsd xmm9, xmm9, xmm7
    vaddsd xmm9, xmm9, xmm8
    vaddsd xmm9, xmm9, xmm2
    vaddsd xmm9, xmm9, xmm4

    vmulsd xmm10, xmm3, xmm1
    vaddsd xmm10, xmm10, xmm9
    vmulsd xmm10, xmm10, xmm0
    vaddsd xmm10, xmm10, xmm3

    vmovsd [rdi + rax], xmm10

    add rax, 8
    dec rdx
    jnz .k_scalar_loop

.j_loop_next:
    add rsi, r11
    add rdi, r11
    dec r9
    jnz .j_loop

# Next i plane
    add r15, r10
    add rbp, r10
    dec r8
    jnz .i_loop

# End of kernel: swap src and dst for next half-step
    xchg r13, r14
    dec r12
    jnz .half_step_loop

# Epilogue: restore callee-saved registers
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

.size heat3d, .-heat3d
