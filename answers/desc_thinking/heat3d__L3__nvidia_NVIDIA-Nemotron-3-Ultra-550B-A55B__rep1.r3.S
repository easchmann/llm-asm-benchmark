.section .rodata
.align 16
c_0_125: .double 0.125
c_0_25:  .double 0.25

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
    # Each tstep consists of two passes (A->B then B->A), so double the loop count.
    addq %rdi, %rdi            # tsteps *= 2
    movq %rdx, %r8             # r8 = src (A)
    movq %rcx, %r9             # r9 = dst (B)

    # Compute strides in bytes
    movq %rsi, %r10            # r10 = n
    shlq $3, %r10              # r10 = stride_j = n * 8
    movq %rsi, %r11
    imulq %r10, %r11           # r11 = stride_i = n * n * 8

    # n_minus_2 = n - 2 (upper bound for interior indices)
    leaq -2(%rsi), %rsi        # rsi = n-2

    # vector_k_limit = n-5 (last k index where a full 4-element vector fits)
    movq %rsi, %rdx
    subq $3, %rdx
    jge 1f
    xorq %rdx, %rdx
1:

    # Load constants into YMM registers (broadcast to all lanes)
    vbroadcastsd c_0_125(%rip), %ymm0   # 0.125
    vbroadcastsd c_0_25(%rip),  %ymm1   # 0.25

    testq %rdi, %rdi
    jz .L_done

.L_tsteps_loop:
    # ==================== Pass: src = r8, dst = r9 ====================
    # Compute end_src_plane_i = r8 + rsi * r11
    movq %rsi, %rcx
    imulq %r11, %rcx
    addq %r8, %rcx            # rcx = end_src_plane_i
    leaq (%r8,%r11), %r12     # r12 = src_plane_i (i=1)
    leaq (%r9,%r11), %r13     # r13 = dst_plane_i (i=1)

.L_i_loop:
    # Save plane pointers and end_src_plane_i for j loop
    pushq %r12                # src_plane_i
    pushq %r13                # dst_plane_i
    pushq %rcx                # end_src_plane_i

    # Initialize row pointers for j=1
    # Stack: 0(%rsp)=end_src_plane_i, 8(%rsp)=dst_plane_i, 16(%rsp)=src_plane_i
    movq 16(%rsp), %r12       # src_plane_i
    addq %r10, %r12           # r12 = row_j (src_plane_i + stride_j)
    movq 16(%rsp), %r13       # r13 = row_jm1 (src_plane_i, j=0)
    movq 16(%rsp), %r14
    leaq (%r14,%r10,2), %r14  # r14 = row_jp1 (src_plane_i + 2*stride_j, j=2)
    movq 16(%rsp), %r15
    subq %r11, %r15
    addq %r10, %r15           # r15 = row_iminus_j (src_plane_i - stride_i + stride_j, i-1,j=1)
    movq 16(%rsp), %rbx
    addq %r11, %rbx
    addq %r10, %rbx           # rbx = row_iplus_j (src_plane_i + stride_i + stride_j, i+1,j=1)
    movq 8(%rsp), %rbp
    addq %r10, %rbp           # rbp = dst_row (dst_plane_i + stride_j, j=1)
    # row_j_limit = src_plane_i + rsi * r10
    movq %rsi, %rax
    imulq %r10, %rax
    addq 16(%rsp), %rax
    movq %rax, %rcx           # rcx = row_j_limit

.L_j_loop:
    movq $1, %rax             # k_idx = 1
    cmpq %rdx, %rax
    jg .L_k_scalar

.L_k_vector_loop:
    vmovupd (%r12,%rax,8), %ymm2          # current (k_idx .. k_idx+3)
    vmovupd -8(%r12,%rax,8), %ymm3        # left neighbor (k_idx-1 .. k_idx+2)
    vaddpd 8(%r12,%rax,8), %ymm3, %ymm3   # right neighbor (k_idx+1 .. k_idx+4)
    vaddpd (%r13,%rax,8), %ymm3, %ymm3    # j-1 neighbor
    vaddpd (%r14,%rax,8), %ymm3, %ymm3    # j+1 neighbor
    vaddpd (%r15,%rax,8), %ymm3, %ymm3    # i-1 neighbor
    vaddpd (%rbx,%rax,8), %ymm3, %ymm3    # i+1 neighbor
    vmulpd %ymm0, %ymm3, %ymm3            # * 0.125
    vmulpd %ymm1, %ymm2, %ymm2            # * 0.25
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rbp,%rax,8)          # store result
    addq $4, %rax
    cmpq %rdx, %rax
    jle .L_k_vector_loop

.L_k_scalar:
    cmpq %rsi, %rax
    jg .L_k_done

.L_k_scalar_loop:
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
    jle .L_k_scalar_loop

.L_k_done:
    # Update row pointers for next j
    addq %r10, %r12
    addq %r10, %r13
    addq %r10, %r14
    addq %r10, %r15
    addq %r10, %rbx
    addq %r10, %rbp
    cmpq %rcx, %r12
    jle .L_j_loop

    # Restore plane pointers and end_src_plane_i
    popq %rcx
    popq %r13
    popq %r12
    addq %r11, %r12
    addq %r11, %r13
    cmpq %rcx, %r12
    jle .L_i_loop

    # ==================== Swap src and dst for next pass ====================
    movq %r8, %rax
    movq %r9, %r8
    movq %rax, %r9

    # Decrement tsteps counter (each iteration does one pass; we doubled tsteps initially)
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
