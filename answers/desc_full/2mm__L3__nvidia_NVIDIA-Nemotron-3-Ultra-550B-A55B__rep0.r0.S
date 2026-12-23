.section .text
.globl mm2
.type mm2, @function
mm2:
    // Save callee-saved registers
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    // Load stack arguments (B, C, D) after the 6 pushes (48 bytes)
    // Original stack args at 8, 16, 24(%rsp) -> now at 56, 64, 72(%rsp)
    mov 56(%rsp), %r10      // B
    mov 64(%rsp), %r11      // C
    mov 72(%rsp), %r12      // D

    // Broadcast alpha and beta to YMM registers (4 doubles each)
    vbroadcastsd %xmm0, %ymm0       // ymm0 = alpha
    vbroadcastsd %xmm1, %ymm1       // ymm1 = beta

    // ============================================================
    // First kernel: tmp = alpha * A * B
    // tmp (ni x nj) = alpha * A (ni x nk) * B (nk x nj)
    // Loop order: i, k, j (vectorized over j)
    // Registers:
    //   rdi = ni, rsi = nj, rdx = nk, rcx = nl
    //   r8  = tmp base, r9 = A base, r10 = B base
    //   rax = tmp_row, rbx = A_row, rbp = B_base, r9 = B_row (scratch)
    //   r13 = i, r14 = k, r15 = j
    // ============================================================
    mov %r8, %rax           // tmp_row = tmp
    mov %r9, %rbx           // A_row = A
    mov %r10, %rbp          // B_base = B
    xor %r13, %r13          // i = 0

i_loop1:
    // Zero tmp_row[0:nj]
    vxorpd %ymm2, %ymm2, %ymm2
    xor %r15, %r15          // j = 0
zero_loop:
    cmp %rsi, %r15
    jge zero_loop_end
    lea 4(%r15), %r10
    cmp %rsi, %r10
    jg zero_remainder
    vmovupd %ymm2, (%rax, %r15, 8)
    add $4, %r15
    jmp zero_loop
zero_remainder:
    vmovsd %xmm2, (%rax, %r15, 8)
    inc %r15
    cmp %rsi, %r15
    jl zero_remainder
    jmp zero_loop_end
zero_loop_end:

    // k loop
    mov %rbp, %r9           // B_row = B_base
    xor %r14, %r14          // k = 0
k_loop:
    cmp %rdx, %r14
    jge k_loop_end

    // Load a = A_row[k], compute alpha*a, broadcast to ymm3
    vmovsd (%rbx, %r14, 8), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vbroadcastsd %xmm3, %ymm3

    // j loop (vectorized by 4)
    xor %r15, %r15          // j = 0
j_loop:
    cmp %rsi, %r15
    jge j_loop_end
    lea 4(%r15), %r10
    cmp %rsi, %r10
    jg j_remainder

    vmovupd (%r9, %r15, 8), %ymm4      // B_vec
    vmovupd (%rax, %r15, 8), %ymm5     // tmp_vec
    vmulpd %ymm3, %ymm4, %ymm4         // ymm4 = a_alpha * B_vec
    vaddpd %ymm4, %ymm5, %ymm5         // tmp_vec += ...
    vmovupd %ymm5, (%rax, %r15, 8)

    add $4, %r15
    jmp j_loop
j_remainder:
    // Scalar remainder
    vmovsd (%r9, %r15, 8), %xmm4
    vmovsd (%rax, %r15, 8), %xmm5
    vmulsd %xmm3, %xmm4, %xmm4
    vaddsd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, (%rax, %r15, 8)
    inc %r15
    cmp %rsi, %r15
    jl j_remainder
    jmp j_loop_end
j_loop_end:

    inc %r14
    add %rsi, %r9           // B_row += nj
    jmp k_loop
k_loop_end:

    // Next i
    inc %r13
    add %rsi, %rax          // tmp_row += nj
    add %rdx, %rbx          // A_row += nk
    cmp %rdi, %r13
    jl i_loop1

    // ============================================================
    // Second kernel: D = beta * D + tmp * C
    // D (ni x nl) = beta * D + tmp (ni x nj) * C (nj x nl)
    // Loop order: i, scale D by beta, then j, l (vectorized over l)
    // Registers:
    //   rax = D_row, rbx = tmp_row, rbp = C_base, r9 = C_row
    //   r13 = i, r14 = j, r15 = l
    // ============================================================
    mov %r12, %rax          // D_row = D
    mov %r8, %rbx           // tmp_row = tmp
    mov %r11, %rbp          // C_base = C
    xor %r13, %r13          // i = 0

i_loop2:
    // Scale D_row by beta
    xor %r15, %r15          // l = 0
scale_loop:
    cmp %rcx, %r15
    jge scale_loop_end
    lea 4(%r15), %r10
    cmp %rcx, %r10
    jg scale_remainder
    vmovupd (%rax, %r15, 8), %ymm4
    vmulpd %ymm1, %ymm4, %ymm4
    vmovupd %ymm4, (%rax, %r15, 8)
    add $4, %r15
    jmp scale_loop
scale_remainder:
    vmovsd (%rax, %r15, 8), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4
    vmovsd %xmm4, (%rax, %r15, 8)
    inc %r15
    cmp %rcx, %r15
    jl scale_remainder
    jmp scale_loop_end
scale_loop_end:

    // Accumulate tmp * C
    mov %rbp, %r9           // C_row = C_base
    xor %r14, %r14          // j = 0
j_loop2:
    cmp %rsi, %r14
    jge j_loop2_end

    // Load t = tmp_row[j], broadcast to ymm3
    vmovsd (%rbx, %r14, 8), %xmm3
    vbroadcastsd %xmm3, %ymm3

    // l loop (vectorized by 4)
    xor %r15, %r15          // l = 0
l_loop:
    cmp %rcx, %r15
    jge l_loop_end
    lea 4(%r15), %r10
    cmp %rcx, %r10
    jg l_remainder

    vmovupd (%r9, %r15, 8), %ymm4      // C_vec
    vmovupd (%rax, %r15, 8), %ymm5     // D_vec
    vmulpd %ymm3, %ymm4, %ymm4         // ymm4 = t * C_vec
    vaddpd %ymm4, %ymm5, %ymm5         // D_vec += ...
    vmovupd %ymm5, (%rax, %r15, 8)

    add $4, %r15
    jmp l_loop
l_remainder:
    vmovsd (%r9, %r15, 8), %xmm4
    vmovsd (%rax, %r15, 8), %xmm5
    vmulsd %xmm3, %xmm4, %xmm4
    vaddsd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, (%rax, %r15, 8)
    inc %r15
    cmp %rcx, %r15
    jl l_remainder
    jmp l_loop_end
l_loop_end:

    inc %r14
    add %rcx, %r9           // C_row += nl
    jmp j_loop2
j_loop2_end:

    // Next i
    inc %r13
    add %rcx, %rax          // D_row += nl
    add %rsi, %rbx          // tmp_row += nj
    cmp %rdi, %r13
    jl i_loop2

    // Restore callee-saved registers and return
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size mm2, .-mm2
