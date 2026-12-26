.section .rodata
.align 16
c_0_125: .double 0.125
c_0_25:  .double 0.25

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq %rdx, %r8            # r8 = A
    movq %rcx, %r9            # r9 = B

    # Compute strides in bytes
    movq %rsi, %r10
    shlq $3, %r10             # r10 = stride_j = n * 8
    movq %rsi, %r11
    imulq %r10, %r11          # r11 = stride_i = n * n * 8

    # n_minus_2 = n - 2 (upper bound for interior indices)
    leaq -2(%rsi), %rsi       # rsi = n-2

    # vector_k_limit = n-5 (last k index where a full 4-element vector fits)
    movq %rsi, %rdx
    subq $3, %rdx
    jge 1f
    xorq %rdx, %rdx
1:

    # Load constants into YMM registers
    vbroadcastsd c_0_125(%rip), %ymm0
    vbroadcastsd c_0_25(%rip),  %ymm1

    # Outer tsteps loop
    testq %rdi, %rdi
    jz .L_done

.L_tsteps_loop:
    # ==================== Pass 1: src = r8 (A), dst = r9 (B) ====================
    # Compute end_src_plane_i = r8 + rsi * r11
    movq %rsi, %rcx
    imulq %r11, %rcx
    addq %r8, %rcx            # rcx = end_src_plane_i
    leaq (%r8,%r11), %r12     # r12 = src_plane_i (i=1)
    leaq (%r9,%r11), %r13     # r13 = dst_plane_i (i=1)

.L_i_loop_1:
    # Save plane pointers and end_src_plane_i for j loop
    pushq %r12                # src_plane_i
    pushq %r13                # dst_plane_i
    pushq %rcx                # end_src_plane_i

    # Initialize row pointers for j=1
    # Stack: 0(%rsp)=end_src_plane_i, 8(%rsp)=dst_plane_i, 16(%rsp)=src_plane_i
    movq 16(%rsp), %r12
    addq %r10, %r12           # r12 = row_j (src_plane_i + stride_j)
    movq 16(%rsp), %r13       # r13 = row_jm1 (src_plane_i)
    movq 16(%rsp), %r14
    leaq (%r14,%r10,2), %r14  # r14 = row_jp1 (src_plane_i + 2*stride_j)
    movq 16(%rsp), %r15
    subq %r11, %r15
    addq %r10, %r15           # r15 = row_iminus_j (src_plane_i - stride_i + stride_j)
    movq 16(%rsp), %rbx
    addq %r11, %rbx
    addq %r10, %rbx           # rbx = row_iplus_j (src_plane_i + stride_i + stride_j)
    movq 8(%rsp), %rbp
    addq %r10, %rbp           # rbp = dst_row (dst_plane_i + stride_j)
    # row_j_limit = src_plane_i + rsi * r10
    movq %rsi, %rax
    imulq %r10, %rax
    addq 16(%rsp), %rax
    movq %rax, %rcx           # rcx = row_j_limit

.L_j_loop_1:
    movq $1, %rax             # k_idx = 1
    cmpq %rdx, %rax
    jg .L_k_scalar_1

.L_k_vector_loop_1:
    vmovupd (%r12,%rax,8), %ymm2          # current
    vmovupd -8(%r12,%rax,8), %ymm3        # left neighbor (k-1)
    vaddpd 8(%r12,%rax,8), %ymm3, %ymm3   # right neighbor (k+1)  <-- FIXED: was 32
    vaddpd (%r13,%rax,8), %ymm3, %ymm3    # j-1
    vaddpd (%r14,%rax,8), %ymm3, %ymm3    # j+1
    vaddpd (%r15,%rax,8), %ymm3, %ymm3    # i-1
    vaddpd (%rbx,%rax,8), %ymm3, %ymm3    # i+1
    vmulpd %ymm0, %ymm3, %ymm3            # * 0.125
    vmulpd %ymm1, %ymm2, %ymm2            # * 0.25
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rbp,%rax,8)
    addq $4, %rax
    cmpq %rdx, %rax
    jle .L_k_vector_loop_1

.L_k_scalar_1:
    cmpq %rsi, %rax
    jg .L_k_done_1

.L_k_scalar_loop_1:
    vmovsd (%r12,%rax,8), %xmm2
    vmovsd -8(%r12,%rax,8), %xmm3
    vaddsd 8(%r12,%rax,8), %xmm3, %xmm3
    vaddsd (%r13,%rax,8), %xmm3, %xmm3
    vaddsd (%r14,%rax,8), %xmm3, %xmm3
    vaddsd (%r15,%rax,8), %xmm3, %xmm3
    vaddsd (%rbx,%rax,8), %xmm3, %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%rbp,%rax,8)
    incq %rax
    cmpq %rsi, %rax
    jle .L_k_scalar_loop_1

.L_k_done_1:
    # Update row pointers for next j
    addq %r10, %r12
    addq %r10, %r13
    addq %r10, %r14
    addq %r10, %r15
    addq %r10, %rbx
    addq %r10, %rbp
    cmpq %rcx, %r12
    jle .L_j_loop_1

    # Restore plane pointers and end_src_plane_i
    popq %rcx
    popq %r13
    popq %r12
    addq %r11, %r12
    addq %r11, %r13
    cmpq %rcx, %r12
    jle .L_i_loop_1

    # ==================== Pass 2: swap r8 and r9 ====================
    movq %r8, %rax
    movq %r9, %r8
    movq %rax, %r9

    # Compute end_src_plane_i = r8 + rsi * r11
    movq %rsi, %rcx
    imulq %r11, %rcx
    addq %r8, %rcx
    leaq (%r8,%r11), %r12
    leaq (%r9,%r11), %r13

.L_i_loop_2:
    pushq %r12
    pushq %r13
    pushq %rcx

    movq 16(%rsp), %r12
    addq %r10, %r12
    movq 16(%rsp), %r13
    movq 16(%rsp), %r14
    leaq (%r14,%r10,2), %r14
    movq 16(%rsp), %r15
    subq %r11, %r15
    addq %r10, %r15
    movq 16(%rsp), %rbx
    addq %r11, %rbx
    addq %r10, %rbx
    movq 8(%rsp), %rbp
    addq %r10, %rbp
    movq %rsi, %rax
    imulq %r10, %rax
    addq 16(%rsp), %rax
    movq %rax, %rcx

.L_j_loop_2:
    movq $1, %rax
    cmpq %rdx, %rax
    jg .L_k_scalar_2

.L_k_vector_loop_2:
    vmovupd (%r12,%rax,8), %ymm2
    vmovupd -8(%r12,%rax,8), %ymm3
    vaddpd 8(%r12,%rax,8), %ymm3, %ymm3   # <-- FIXED: was 32
    vaddpd (%r13,%rax,8), %ymm3, %ymm3
    vaddpd (%r14,%rax,8), %ymm3, %ymm3
    vaddpd (%r15,%rax,8), %ymm3, %ymm3
    vaddpd (%rbx,%rax,8), %ymm3, %ymm3
    vmulpd %ymm0, %ymm3, %ymm3
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rbp,%rax,8)
    addq $4, %rax
    cmpq %rdx, %rax
    jle .L_k_vector_loop_2

.L_k_scalar_2:
    cmpq %rsi, %rax
    jg .L_k_done_2

.L_k_scalar_loop_2:
    vmovsd (%r12,%rax,8), %xmm2
    vmovsd -8(%r12,%rax,8), %xmm3
    vaddsd 8(%r12,%rax,8), %xmm3, %xmm3
    vaddsd (%r13,%rax,8), %xmm3, %xmm3
    vaddsd (%r14,%rax,8), %xmm3, %xmm3
    vaddsd (%r15,%rax,8), %xmm3, %xmm3
    vaddsd (%rbx,%rax,8), %xmm3, %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%rbp,%rax,8)
    incq %rax
    cmpq %rsi, %rax
    jle .L_k_scalar_loop_2

.L_k_done_2:
    addq %r10, %r12
    addq %r10, %r13
    addq %r10, %r14
    addq %r10, %r15
    addq %r10, %rbx
    addq %r10, %rbp
    cmpq %rcx, %r12
    jle .L_j_loop_2

    popq %rcx
    popq %r13
    popq %r12
    addq %r11, %r12
    addq %r11, %r13
    cmpq %rcx, %r12
    jle .L_i_loop_2

    # End of two passes, next tstep
    decq %rdi
    jnz .L_tsteps_loop

.L_done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
