.section .text
.globl mm2
.type mm2, @function
mm2:
    // Prologue: save callee-saved registers
    pushq %rbp
    .cfi_def_cfa_offset 16
    .cfi_offset %rbp, -16
    movq %rsp, %rbp
    .cfi_def_cfa_register %rbp
    pushq %rbx
    .cfi_offset %rbx, -24
    pushq %r11
    .cfi_offset %r11, -32
    pushq %r12
    .cfi_offset %r12, -40
    pushq %r13
    .cfi_offset %r13, -48
    pushq %r14
    .cfi_offset %r14, -56
    pushq %r15
    .cfi_offset %r15, -64

    // Save nl (passed in RCX) to stack slot -56(%rbp)
    movq %rcx, -56(%rbp)

    // Load stack arguments: B, C, D (at 16, 24, 32(%rbp) after return address at 8(%rbp))
    movq 16(%rbp), %r10   // B
    movq 24(%rbp), %r11   // C
    movq 32(%rbp), %r12   // D

    // Copy integer arguments to callee-saved registers
    movq %rdi, %r13       // ni
    movq %rsi, %r14       // nj
    movq %rdx, %r15       // nk
    // nl is in -56(%rbp), will be reloaded later

    // Broadcast alpha and beta to YMM registers
    vbroadcastsd %xmm0, %ymm2   // ymm2 = alpha
    vbroadcastsd %xmm1, %ymm3   // ymm3 = beta

    // ============================================================
    // Zero tmp matrix (ni x nj)
    // tmp base in %r8, ni in %r13, nj in %r14
    // ============================================================
    movq %r8, %rdi            // tmp_row = tmp base
    xorq %rax, %rax           // i = 0
zero_i_loop:
    cmpq %r13, %rax
    jge zero_i_done

    vxorpd %ymm0, %ymm0, %ymm0   // zero vector
    movq %r14, %r11
    shrq $2, %r11                // vector_count = nj/4
    xorq %rcx, %rcx              // j_offset = 0
    testq %r11, %r11
    jz zero_vec_done
zero_vec_loop:
    vmovupd %ymm0, (%rdi, %rcx)
    addq $32, %rcx
    decq %r11
    jnz zero_vec_loop
zero_vec_done:
    movq %r14, %r11
    andq $3, %r11                // remainder
    testq %r11, %r11
    jz zero_row_done
zero_scalar_loop:
    vmovsd %xmm0, (%rdi, %rcx)
    addq $8, %rcx
    decq %r11
    jnz zero_scalar_loop
zero_row_done:
    leaq (%rdi, %r14, 8), %rdi   // tmp_row += nj*8
    incq %rax
    jmp zero_i_loop
zero_i_done:

    // ============================================================
    // First multiplication: tmp = alpha * A * B
    // A: %r9, B: %r10, tmp: %r8, ni: %r13, nj: %r14, nk: %r15
    // ============================================================
    movq %r8, %rdi            // tmp_row = tmp base
    movq %r9, %rsi            // A_row = A base
    xorq %rax, %rax           // i = 0
i_loop:
    cmpq %r13, %rax
    jge i_loop_done

    xorq %rbx, %rbx           // k = 0
    movq %r10, %rdx           // B_row_ptr = B base
k_loop:
    cmpq %r15, %rbx
    jge k_loop_done

    // Load a = A_row[k] * alpha
    vmovsd (%rsi, %rbx, 8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4   // xmm2 = alpha (low 64 bits of ymm2)
    vbroadcastsd %xmm4, %ymm4

    // Vectorized inner loop over j
    movq %r14, %r11
    shrq $2, %r11                // vector_count = nj/4
    xorq %rcx, %rcx              // j_offset = 0
    testq %r11, %r11
    jz vec_loop_done
vec_loop:
    vmovupd (%rdx, %rcx), %ymm5   // load B
    vmovupd (%rdi, %rcx), %ymm6   // load tmp
    vmulpd %ymm4, %ymm5, %ymm5    // ymm5 = a * B
    vaddpd %ymm5, %ymm6, %ymm6    // tmp += a * B
    vmovupd %ymm6, (%rdi, %rcx)
    addq $32, %rcx
    decq %r11
    jnz vec_loop
vec_loop_done:
    // Scalar remainder
    movq %r14, %r11
    andq $3, %r11
    testq %r11, %r11
    jz scalar_done
scalar_loop:
    vmovsd (%rdx, %rcx), %xmm5
    vmovsd (%rdi, %rcx), %xmm6
    vmulsd %xmm4, %xmm5, %xmm5
    vaddsd %xmm5, %xmm6, %xmm6
    vmovsd %xmm6, (%rdi, %rcx)
    addq $8, %rcx
    decq %r11
    jnz scalar_loop
scalar_done:

    // Next k
    incq %rbx
    leaq (%rdx, %r14, 8), %rdx   // B_row_ptr += nj*8
    jmp k_loop
k_loop_done:

    // Next i
    leaq (%rdi, %r14, 8), %rdi   // tmp_row += nj*8
    leaq (%rsi, %r15, 8), %rsi   // A_row += nk*8
    incq %rax
    jmp i_loop
i_loop_done:

    // ============================================================
    // Second multiplication: D = tmp * C + beta * D
    // Reload nl, C, D
    // ============================================================
    movq -56(%rbp), %rcx   // nl
    movq 24(%rbp), %r11    // C base
    movq 32(%rbp), %r12    // D base

    // tmp base in %r8, ni in %r13, nj in %r14, nl in %rcx
    // beta in %ymm3
    xorq %rax, %rax       // i = 0
    movq %r8, %rsi        // tmp_row = tmp base
    movq %r12, %rdi       // D_row = D base
i_loop2:
    cmpq %r13, %rax
    jge i_loop2_done

    // Scale D_row by beta
    movq %rcx, %r15
    shrq $2, %r15                // vector_count = nl/4
    xorq %rdx, %rdx              // l_offset = 0
    testq %r15, %r15
    jz scale_vec_done
scale_vec_loop:
    vmovupd (%rdi, %rdx), %ymm5
    vmulpd %ymm3, %ymm5, %ymm5
    vmovupd %ymm5, (%rdi, %rdx)
    addq $32, %rdx
    decq %r15
    jnz scale_vec_loop
scale_vec_done:
    movq %rcx, %r10
    andq $3, %r10                // remainder
    testq %r10, %r10
    jz scale_done
scale_scalar_loop:
    vmovsd (%rdi, %rdx), %xmm5
    vmulsd %xmm3, %xmm5, %xmm5
    vmovsd %xmm5, (%rdi, %rdx)
    addq $8, %rdx
    decq %r10
    jnz scale_scalar_loop
scale_done:

    // Accumulate tmp * C
    xorq %rbx, %rbx       // j = 0
    movq %r11, %r9        // C_row = C base
j_loop:
    cmpq %r14, %rbx
    jge j_loop_done

    // Load t = tmp_row[j]
    vmovsd (%rsi, %rbx, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    // Vectorized inner loop over l
    movq %rcx, %r15
    shrq $2, %r15                // vector_count = nl/4
    xorq %rdx, %rdx              // l_offset = 0
    testq %r15, %r15
    jz vec_loop2_done
vec_loop2:
    vmovupd (%r9, %rdx), %ymm5   // load C
    vmovupd (%rdi, %rdx), %ymm6   // load D
    vmulpd %ymm4, %ymm5, %ymm5    // ymm5 = t * C
    vaddpd %ymm5, %ymm6, %ymm6    // D += t * C
    vmovupd %ymm6, (%rdi, %rdx)
    addq $32, %rdx
    decq %r15
    jnz vec_loop2
vec_loop2_done:
    // Scalar remainder
    movq %rcx, %r10
    andq $3, %r10
    testq %r10, %r10
    jz scalar_done2
scalar_loop2:
    vmovsd (%r9, %rdx), %xmm5
    vmovsd (%rdi, %rdx), %xmm6
    vmulsd %xmm4, %xmm5, %xmm5
    vaddsd %xmm5, %xmm6, %xmm6
    vmovsd %xmm6, (%rdi, %rdx)
    addq $8, %rdx
    decq %r10
    jnz scalar_loop2
scalar_done2:

    // Next j
    incq %rbx
    leaq (%r9, %rcx, 8), %r9   // C_row += nl*8
    jmp j_loop
j_loop_done:

    // Next i
    leaq (%rsi, %r14, 8), %rsi   // tmp_row += nj*8
    leaq (%rdi, %rcx, 8), %rdi   // D_row += nl*8
    incq %rax
    jmp i_loop2
i_loop2_done:

    // ============================================================
    // Epilogue: restore callee-saved registers and return
    // ============================================================
    popq %r15
    .cfi_restore %r15
    popq %r14
    .cfi_restore %r14
    popq %r13
    .cfi_restore %r13
    popq %r12
    .cfi_restore %r12
    popq %r11
    .cfi_restore %r11
    popq %rbx
    .cfi_restore %rbx
    popq %rbp
    .cfi_def_cfa %rsp, 8
    .cfi_restore %rbp
    ret

.size mm2, .-mm2
