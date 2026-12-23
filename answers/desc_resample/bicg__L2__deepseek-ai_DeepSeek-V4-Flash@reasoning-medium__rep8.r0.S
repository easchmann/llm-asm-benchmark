    .text
    .globl bicg
    .type bicg, @function

bicg:
    // Save callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13

    // Load r (7th argument) from stack: at original stack + 8, now rsp+40
    mov 40(%rsp), %r10

    // Save m, n
    mov %rdi, %r12          // m
    mov %rsi, %r13          // n

    // row_ptr = A
    mov %rdx, %r11

    // i = 0
    xor %ebx, %ebx

.L_row_loop:
    // if (i >= n) goto done
    cmp %r13, %rbx
    jge .L_done

    // j = 0
    xor %ebp, %ebp
    // vector accumulator for q (4 lanes)
    vxorpd %ymm0, %ymm0, %ymm0
    // scalar accumulator for q (tail)
    vxorpd %xmm2, %xmm2, %xmm2

.L_vec_loop:
    // if (j + 4 > m) goto scalar_tail
    lea 4(%rbp), %rax
    cmp %r12, %rax
    jg .L_scalar_tail

    // Load A[i*m + j : j+4]
    vmovupd (%r11,%rbp,8), %ymm3
    // Load p[j : j+4]
    vmovupd (%r9,%rbp,8), %ymm4
    // q_acc += A * p
    vfmadd231pd %ymm3, %ymm4, %ymm0

    // Load s[j : j+4]
    vmovupd (%rcx,%rbp,8), %ymm5
    // broadcast r[i]
    vbroadcastsd (%r10,%rbx,8), %ymm6
    // s[j:j+4] += A * r[i]
    vfmadd231pd %ymm3, %ymm6, %ymm5
    // store s[j:j+4]
    vmovupd %ymm5, (%rcx,%rbp,8)

    add $4, %rbp
    jmp .L_vec_loop

.L_scalar_tail:
    // if (j >= m) goto end_inner
    cmp %r12, %rbp
    jge .L_end_inner

.L_scalar_loop:
    // a = A[i*m + j]
    movsd (%r11,%rbp,8), %xmm3
    // p_j = p[j]
    movsd (%r9,%rbp,8), %xmm4
    // q_scalar += a * p_j
    vfmadd231sd %xmm3, %xmm4, %xmm2

    // s_j = s[j]
    movsd (%rcx,%rbp,8), %xmm5
    // r_i = r[i]
    movsd (%r10,%rbx,8), %xmm6
    // s_j += a * r_i
    vfmadd231sd %xmm3, %xmm6, %xmm5
    // store s_j
    movsd %xmm5, (%rcx,%rbp,8)

    inc %rbp
    cmp %r12, %rbp
    jl .L_scalar_loop

.L_end_inner:
    // Horizontal sum of ymm0 (4 doubles)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0
    // Add scalar tail sum
    vaddsd %xmm2, %xmm0, %xmm0
    // Store q[i]
    movsd %xmm0, (%r8,%rbx,8)

    // row_ptr += m * 8
    mov %r12, %rax
    shl $3, %rax
    add %rax, %r11

    inc %rbx
    jmp .L_row_loop

.L_done:
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size bicg, .-bicg
