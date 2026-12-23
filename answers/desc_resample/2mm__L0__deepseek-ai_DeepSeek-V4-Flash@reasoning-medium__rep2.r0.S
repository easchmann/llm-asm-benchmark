    .text
    .globl mm2
    .type mm2, @function
mm2:
    # Prologue
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $72, %rsp

    # Load arguments
    movq %rdi, %rbx          # ni
    movq %rsi, %r12          # nj
    movq %rdx, %r13          # nk
    movq %rcx, %r14          # nl

    movq 16(%rbp), %r15      # tmp
    movq 24(%rbp), %rax
    movq %rax, -56(%rbp)     # store A
    movq 32(%rbp), %rax
    movq %rax, -64(%rbp)     # store B
    movq 40(%rbp), %rax
    movq %rax, -32(%rbp)     # store C
    movq 48(%rbp), %rax
    movq %rax, -24(%rbp)     # store D

    vmovapd %xmm0, %xmm13    # alpha
    vmovapd %xmm1, %xmm14    # beta

    # Precompute chunks
    movq %r12, %rax
    shrq $2, %rax
    movq %rax, -40(%rbp)     # nj_chunks

    movq %r14, %rax
    shrq $2, %rax
    movq %rax, -48(%rbp)     # nl_chunks

    # ===== First phase: tmp = alpha * A * B =====
    xorl %ecx, %ecx          # i = 0
.L_i_loop:
    cmpq %rbx, %rcx
    jge .L_i_loop_end

    # tmp_row = tmp + i*nj
    movq %rcx, %rax
    imulq %r12, %rax
    leaq (%r15,%rax,8), %rdi

    # Zero tmp_row (vector and scalar)
    xorl %r10d, %r10d        # j = 0
    movq -40(%rbp), %rax     # nj_chunks
    testq %rax, %rax
    jz .L_zero_tail_start
.L_zero_chunk:
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%r10,8)
    addq $4, %r10
    decq %rax
    jnz .L_zero_chunk
.L_zero_tail_start:
.L_zero_tail:
    cmpq %r12, %r10
    jge .L_zero_tail_end
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi,%r10,8)
    incq %r10
    jmp .L_zero_tail
.L_zero_tail_end:

    # A_row = A + i*nk
    movq -56(%rbp), %rax
    movq %rcx, %rdx
    imulq %r13, %rdx
    leaq (%rax,%rdx,8), %rsi

    # k = 0
    xorl %edx, %edx
.L_k_loop:
    cmpq %r13, %rdx
    jge .L_k_loop_end

    # a = alpha * A[i*nk+k]
    vmovsd (%rsi), %xmm2
    vmulsd %xmm13, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2
    addq $8, %rsi            # advance A_row pointer

    # B_row = B + k*nj
    movq -64(%rbp), %r9
    movq %rdx, %rax
    imulq %r12, %rax
    leaq (%r9,%rax,8), %r8

    # Vector loop (j in chunks of 4)
    xorl %r11d, %r11d        # j = 0
    movq -40(%rbp), %rax
    testq %rax, %rax
    jz .L_tail_start
.L_chunk_loop:
    vmovupd (%r8,%r11,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vmovupd (%rdi,%r11,8), %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rdi,%r11,8)
    addq $4, %r11
    decq %rax
    jnz .L_chunk_loop
.L_tail_start:
.L_tail_loop:
    cmpq %r12, %r11
    jge .L_tail_loop_end
    vmovsd (%r8,%r11,8), %xmm3
    vmulsd %xmm2, %xmm3, %xmm3
    vmovsd (%rdi,%r11,8), %xmm4
    vaddsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, (%rdi,%r11,8)
    incq %r11
    jmp .L_tail_loop
.L_tail_loop_end:

    incq %rdx
    jmp .L_k_loop
.L_k_loop_end:

    incq %rcx
    jmp .L_i_loop
.L_i_loop_end:

    # ===== Second phase: D = beta*D + tmp*C =====
    # Broadcast beta once (kept in ymm14 and xmm14)
    vbroadcastsd %xmm14, %ymm14

    xorl %ecx, %ecx          # i = 0
.L_d_i_loop:
    cmpq %rbx, %rcx
    jge .L_d_i_loop_end

    # D_row = D + i*nl
    movq -24(%rbp), %rax
    movq %rcx, %rdx
    imulq %r14, %rdx
    leaq (%rax,%rdx,8), %rdi

    # tmp_row = tmp + i*nj
    movq %rcx, %rax
    imulq %r12, %rax
    leaq (%r15,%rax,8), %rsi

    # D_row *= beta (vector and scalar)
    xorl %r8d, %r8d          # j = 0
    movq -48(%rbp), %rax     # nl_chunks
    testq %rax, %rax
    jz .L_beta_tail_start
.L_beta_chunk:
    vmovupd (%rdi,%r8,8), %ymm0
    vmulpd %ymm14, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%r8,8)
    addq $4, %r8
    decq %rax
    jnz .L_beta_chunk
.L_beta_tail_start:
.L_beta_tail:
    cmpq %r14, %r8
    jge .L_beta_tail_end
    vmovsd (%rdi,%r8,8), %xmm0
    vmulsd %xmm14, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi,%r8,8)
    incq %r8
    jmp .L_beta_tail
.L_beta_tail_end:

    # C base = -32(%rbp)
    movq -32(%rbp), %r9

    # k = 0
    xorl %edx, %edx
.L_d_k_loop:
    cmpq %r12, %rdx
    jge .L_d_k_loop_end

    # t = tmp[i*nj+k]
    vmovsd (%rsi,%rdx,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # C_row = C + k*nl
    movq %rdx, %rax
    imulq %r14, %rax
    leaq (%r9,%rax,8), %r8

    # Vector accumulate: D_row[j] += t * C_row[j]
    xorl %r10d, %r10d        # j = 0
    movq -48(%rbp), %rax
    testq %rax, %rax
    jz .L_d_tail_start
.L_d_chunk_loop:
    vmovupd (%r8,%r10,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vmovupd (%rdi,%r10,8), %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rdi,%r10,8)
    addq $4, %r10
    decq %rax
    jnz .L_d_chunk_loop
.L_d_tail_start:
.L_d_tail_loop:
    cmpq %r14, %r10
    jge .L_d_tail_loop_end
    vmovsd (%r8,%r10,8), %xmm3
    vmulsd %xmm2, %xmm3, %xmm3
    vmovsd (%rdi,%r10,8), %xmm4
    vaddsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, (%rdi,%r10,8)
    incq %r10
    jmp .L_d_tail_loop
.L_d_tail_loop_end:

    incq %rdx
    jmp .L_d_k_loop
.L_d_k_loop_end:

    incq %rcx
    jmp .L_d_i_loop
.L_d_i_loop_end:

    # Epilogue
    addq $72, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size mm2, .-mm2
