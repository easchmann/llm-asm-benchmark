.section .text
.globl mm2
.type mm2, @function
mm2:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load stack arguments (8th, 9th, 10th) before further stack adjustment
    # After 6 pushes, original RSP+8 is at RSP+56
    movq 56(%rsp), %r10       # B
    movq 64(%rsp), %r11       # C
    movq 72(%rsp), %rbx       # D

    # Move register arguments to callee-saved registers
    movq %rdi, %r12           # ni
    movq %rsi, %r13           # nj
    movq %rdx, %r14           # nk
    movq %rcx, %r15           # nl
    # %r8 = tmp, %r9 = A already in place

    # Allocate stack space for nj_vec, nl_vec, saved C base, and A_base_i
    subq $32, %rsp

    # Save C base for second part
    movq %r11, 16(%rsp)       # save C base

    # Precompute strides
    leaq 0(,%r13,8), %rbp     # tmp_stride = nj * 8
    leaq 0(,%r14,8), %rax     # A_stride = nk * 8

    # Broadcast constants
    vbroadcastsd %xmm0, %ymm2 # alpha
    vbroadcastsd %xmm1, %ymm3 # beta

    # Precompute vector loop bounds (nj_vec = nj & ~3, nl_vec = nl & ~3)
    movq %r13, %rax
    andq $-4, %rax
    movq %rax, (%rsp)         # store nj_vec
    movq %r15, %rax
    andq $-4, %rax
    movq %rax, 8(%rsp)        # store nl_vec

    # ============================================================
    # First computation: tmp = alpha * A * B
    # Loop order: i -> k -> j (vectorized over j)
    # ============================================================
    xorq %rsi, %rsi           # i = 0
.L_i_loop1:
    cmpq %r12, %rsi
    jge .L_i_loop1_end

    # Load nj_vec into %r11 (free in first part, C base saved on stack)
    movq (%rsp), %r11         # nj_vec

    # tmp_row = tmp + i * tmp_stride
    movq %rsi, %rdi
    imulq %rbp, %rdi
    addq %r8, %rdi            # %rdi = tmp_row

    # A_base_i = A + i * A_stride
    leaq 0(,%r14,8), %rax     # %rax = A_stride = nk*8
    movq %rsi, %rdx
    imulq %rax, %rdx
    addq %r9, %rdx
    movq %rdx, %rax           # %rax = A_base_i
    movq %rax, 24(%rsp)       # save A_base_i on stack

    # Zero tmp_row[0:nj]
    vxorpd %ymm0, %ymm0, %ymm0
    xorq %rcx, %rcx           # j = 0
.L_zero_vec1:
    cmpq %r11, %rcx
    jge .L_zero_scalar1
    vmovupd %ymm0, (%rdi, %rcx, 8)
    addq $4, %rcx
    jmp .L_zero_vec1
.L_zero_scalar1:
    cmpq %r13, %rcx
    jge .L_zero_done1
    movq $0, (%rdi, %rcx, 8)
    incq %rcx
    jmp .L_zero_scalar1
.L_zero_done1:

    # Middle loop over k
    xorq %rdx, %rdx           # k = 0
.L_k_loop1:
    cmpq %r14, %rdx
    jge .L_k_loop1_end

    # Load A_base_i from stack
    movq 24(%rsp), %rax       # %rax = A_base_i
    # a = alpha * A[A_base_i + k*8]
    vmovsd (%rax, %rdx, 8), %xmm4
    vmulsd %xmm0, %xmm4, %xmm4        # xmm4 = a (alpha in xmm0)
    vbroadcastsd %xmm4, %ymm4         # ymm4 = {a,a,a,a}

    # B_row = B + k * tmp_stride (use %rax as temporary)
    movq %rdx, %rax
    imulq %rbp, %rax
    addq %r10, %rax           # %rax = B_row

    # Inner vector loop over j
    xorq %rcx, %rcx           # j = 0
.L_j_vec_loop1:
    cmpq %r11, %rcx
    jge .L_j_scalar_loop1
    vmovupd (%rax, %rcx, 8), %ymm0      # load B[k, j:j+3]
    vmovupd (%rdi, %rcx, 8), %ymm1      # load tmp[i, j:j+3]
    vfmadd231pd %ymm4, %ymm0, %ymm1     # tmp = tmp + a * B
    vmovupd %ymm1, (%rdi, %rcx, 8)      # store
    addq $4, %rcx
    jmp .L_j_vec_loop1

.L_j_scalar_loop1:
    cmpq %r13, %rcx
    jge .L_j_done1
    vmovsd (%rax, %rcx, 8), %xmm5
    vmulsd %xmm4, %xmm5, %xmm5
    vmovsd (%rdi, %rcx, 8), %xmm6
    vaddsd %xmm5, %xmm6, %xmm6
    vmovsd %xmm6, (%rdi, %rcx, 8)
    incq %rcx
    jmp .L_j_scalar_loop1

.L_j_done1:
    incq %rdx                 # k++
    jmp .L_k_loop1

.L_k_loop1_end:
    incq %rsi                 # i++
    jmp .L_i_loop1

.L_i_loop1_end:

    # ============================================================
    # Second computation: D = beta * D + tmp * C
    # Loop order: i -> scale D by beta -> k -> j (vectorized over j)
    # ============================================================
    # Restore C base into %r9
    movq 16(%rsp), %r9        # C base
    # nl_stride = nl * 8
    leaq 0(,%r15,8), %r10     # %r10 = nl_stride

    xorq %rsi, %rsi           # i = 0
.L_i_loop2:
    cmpq %r12, %rsi
    jge .L_i_loop2_end

    # Load nl_vec into %r14 (free in second part, nk not used)
    movq 8(%rsp), %r14        # nl_vec

    # tmp_row = tmp + i * tmp_stride
    movq %rsi, %rdi
    imulq %rbp, %rdi
    addq %r8, %rdi            # %rdi = tmp_row

    # D_row = D + i * nl_stride
    movq %rsi, %rax
    imulq %r10, %rax
    addq %rbx, %rax           # %rax = D_row

    # Scale D_row by beta (vector + scalar)
    xorq %rcx, %rcx           # j = 0
.L_scale_vec2:
    cmpq %r14, %rcx
    jge .L_scale_scalar2
    vmovupd (%rax, %rcx, 8), %ymm0
    vmulpd %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rax, %rcx, 8)
    addq $4, %rcx
    jmp .L_scale_vec2
.L_scale_scalar2:
    cmpq %r15, %rcx
    jge .L_scale_done2
    vmovsd (%rax, %rcx, 8), %xmm0
    vmulsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rax, %rcx, 8)
    incq %rcx
    jmp .L_scale_scalar2
.L_scale_done2:

    # Middle loop over k (0 .. nj-1)
    xorq %rdx, %rdx           # k = 0
.L_k_loop2:
    cmpq %r13, %rdx
    jge .L_k_loop2_end

    # t = tmp[tmp_row + k*8]
    vmovsd (%rdi, %rdx, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4 # ymm4 = {t,t,t,t}

    # C_row = C + k * nl_stride
    movq %rdx, %r11
    imulq %r10, %r11
    addq %r9, %r11            # %r11 = C_row

    # Inner vector loop over j
    xorq %rcx, %rcx           # j = 0
.L_j_vec_loop2:
    cmpq %r14, %rcx
    jge .L_j_scalar_loop2
    vmovupd (%rax, %rcx, 8), %ymm0      # load D[i, j:j+3]
    vmovupd (%r11, %rcx, 8), %ymm1      # load C[k, j:j+3]
    vfmadd231pd %ymm4, %ymm1, %ymm0     # D = D + t * C
    vmovupd %ymm0, (%rax, %rcx, 8)      # store
    addq $4, %rcx
    jmp .L_j_vec_loop2

.L_j_scalar_loop2:
    cmpq %r15, %rcx
    jge .L_j_done2
    vmovsd (%r11, %rcx, 8), %xmm5
    vmulsd %xmm4, %xmm5, %xmm5
    vmovsd (%rax, %rcx, 8), %xmm6
    vaddsd %xmm5, %xmm6, %xmm6
    vmovsd %xmm6, (%rax, %rcx, 8)
    incq %rcx
    jmp .L_j_scalar_loop2

.L_j_done2:
    incq %rdx                 # k++
    jmp .L_k_loop2

.L_k_loop2_end:
    incq %rsi                 # i++
    jmp .L_i_loop2

.L_i_loop2_end:

    # Epilogue
    addq $32, %rsp            # deallocate stack locals
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size mm2, .-mm2
