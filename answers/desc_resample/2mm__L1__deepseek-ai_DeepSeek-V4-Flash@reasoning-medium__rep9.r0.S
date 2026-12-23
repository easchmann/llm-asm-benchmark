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
    subq $96, %rsp

    # Save dimensions in callee-saved registers
    movq %rdi, %r12          # ni
    movq %rsi, %r13          # nj
    movq %rdx, %r14          # nk
    movq %rcx, %r15          # nl

    # Save pointers and scalars from stack/xmm
    movq 16(%rbp), %rax
    movq %rax, -48(%rbp)     # B
    movq 24(%rbp), %rax
    movq %rax, -56(%rbp)     # C
    movq 32(%rbp), %rax
    movq %rax, -64(%rbp)     # D
    movsd %xmm0, -72(%rbp)   # alpha
    movsd %xmm1, -80(%rbp)   # beta
    movq %r8, -88(%rbp)      # tmp (save for later)
    movq %r9, -96(%rbp)      # A (save, though we may use r9 later)

    # ---------- Compute tmp = alpha * (A * B) ----------
    # tmp is in r8, A is in r9, B is at -48(%rbp)
    movq $0, %rcx            # i = 0
.L_i_loop_tmp:
    cmpq %r12, %rcx          # i >= ni?
    jge .L_i_loop_tmp_end

    # Compute row pointers
    # tmp_row = tmp + i*nj
    movq %r8, %rdx
    movq %rcx, %rax
    imulq %r13, %rax         # i*nj
    leaq (%rdx,%rax,8), %r10 # tmp_row

    # A_row = A + i*nk
    movq %r9, %rdx
    movq %rcx, %rax
    imulq %r14, %rax         # i*nk
    leaq (%rdx,%rax,8), %r11 # A_row

    # Clear tmp_row (set to zero)
    vpxor %ymm1, %ymm1, %ymm1
    movq $0, %rbx            # j = 0
.L_zero_tmp_row:
    cmpq %r13, %rbx
    jge .L_zero_done
    leaq -4(%r13), %rax
    cmpq %rbx, %rax
    jl .L_zero_scalar
    vmovupd %ymm1, (%r10,%rbx,8)
    addq $4, %rbx
    jmp .L_zero_tmp_row
.L_zero_scalar:
    cmpq %r13, %rbx
    jge .L_zero_done
    movq $0, %rax
    movq %rax, (%r10,%rbx,8)
    incq %rbx
    jmp .L_zero_scalar
.L_zero_done:

    # k loop
    movq $0, %rdx            # k = 0
.L_k_loop_tmp:
    cmpq %r14, %rdx          # k >= nk?
    jge .L_k_loop_tmp_end

    # load a = A_row[k]
    movsd (%r11,%rdx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0 # 4 copies of a

    # B_row = B + k*nj
    movq -48(%rbp), %rax
    movq %rdx, %rsi
    imulq %r13, %rsi         # k*nj
    leaq (%rax,%rsi,8), %rsi # B_row

    # j loop (block 4)
    movq $0, %rbx            # j = 0
.L_j_loop_tmp:
    cmpq %r13, %rbx
    jge .L_j_loop_tmp_end
    leaq -4(%r13), %rax
    cmpq %rbx, %rax
    jl .L_j_scalar_tmp
    # vector: t = t + a*b
    vmovupd (%rsi,%rbx,8), %ymm1   # b
    vmovupd (%r10,%rbx,8), %ymm2   # t
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r10,%rbx,8)
    addq $4, %rbx
    jmp .L_j_loop_tmp
.L_j_scalar_tmp:
    cmpq %r13, %rbx
    jge .L_j_loop_tmp_end
    movsd (%rsi,%rbx,8), %xmm1   # b
    movsd (%r10,%rbx,8), %xmm2   # t
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r10,%rbx,8)
    incq %rbx
    jmp .L_j_scalar_tmp
.L_j_loop_tmp_end:

    incq %rdx
    jmp .L_k_loop_tmp
.L_k_loop_tmp_end:

    # Scale row by alpha
    movsd -72(%rbp), %xmm0
    vbroadcastsd %xmm0, %ymm0
    movq $0, %rbx            # j = 0
.L_scale_tmp_row:
    cmpq %r13, %rbx
    jge .L_scale_done
    leaq -4(%r13), %rax
    cmpq %rbx, %rax
    jl .L_scale_scalar
    vmovupd (%r10,%rbx,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r10,%rbx,8)
    addq $4, %rbx
    jmp .L_scale_tmp_row
.L_scale_scalar:
    cmpq %r13, %rbx
    jge .L_scale_done
    movsd (%r10,%rbx,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%r10,%rbx,8)
    incq %rbx
    jmp .L_scale_scalar
.L_scale_done:

    # next i
    incq %rcx
    jmp .L_i_loop_tmp
.L_i_loop_tmp_end:

    # ---------- Compute D = beta * D + tmp * C ----------
    # Now we can use r9 as i loop counter (A no longer needed)
    movq $0, %r9            # i = 0
.L_i_loop_D:
    cmpq %r12, %r9          # i >= ni?
    jge .L_done_D

    # D_row = D + i*nl
    movq -64(%rbp), %rax
    movq %r9, %rcx
    imulq %r15, %rcx
    leaq (%rax,%rcx,8), %rdi   # D_row

    # tmp_row = tmp + i*nj
    movq %r8, %rax
    movq %r9, %rcx
    imulq %r13, %rcx
    leaq (%rax,%rcx,8), %rsi   # tmp_row

    # j loop for columns of D
    movq $0, %rbx            # j = 0
.L_j_loop_D:
    cmpq %r15, %rbx
    jge .L_j_loop_D_end

    leaq -4(%r15), %rax
    cmpq %rbx, %rax
    jl .L_j_scalar_D

    # vector block
    vmovupd (%rdi,%rbx,8), %ymm0   # d
    movsd -80(%rbp), %xmm1
    vbroadcastsd %xmm1, %ymm1
    vmulpd %ymm1, %ymm0, %ymm0    # d = beta*d

    # p_C = C + j
    movq -56(%rbp), %rax
    leaq (%rax,%rbx,8), %r10      # p_C

    movq $0, %rdx                 # k = 0
.L_k_loop_D_vec:
    cmpq %r13, %rdx
    jge .L_k_loop_D_vec_end
    movsd (%rsi,%rdx,8), %xmm2    # t
    vbroadcastsd %xmm2, %ymm2
    vmovupd (%r10), %ymm3         # cvec
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm0, %ymm3, %ymm0
    incq %rdx
    # p_C += nl*8
    movq %r15, %rcx
    shlq $3, %rcx
    addq %rcx, %r10
    jmp .L_k_loop_D_vec
.L_k_loop_D_vec_end:
    vmovupd %ymm0, (%rdi,%rbx,8)
    addq $4, %rbx
    jmp .L_j_loop_D

.L_j_scalar_D:
    cmpq %r15, %rbx
    jge .L_j_loop_D_end
    # scalar
    movsd (%rdi,%rbx,8), %xmm0
    movsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm0          # beta*D

    # p_C = C + j
    movq -56(%rbp), %rax
    leaq (%rax,%rbx,8), %r10

    movq $0, %rdx               # k
.L_k_loop_D_scalar:
    cmpq %r13, %rdx
    jge .L_k_loop_D_scalar_end
    movsd (%rsi,%rdx,8), %xmm2  # t
    mulsd (%r10), %xmm2         # t * c
    addsd %xmm2, %xmm0
    incq %rdx
    movq %r15, %rcx
    shlq $3, %rcx
    addq %rcx, %r10
    jmp .L_k_loop_D_scalar
.L_k_loop_D_scalar_end:
    movsd %xmm0, (%rdi,%rbx,8)
    incq %rbx
    jmp .L_j_scalar_D

.L_j_loop_D_end:
    incq %r9
    jmp .L_i_loop_D
.L_done_D:

    # Epilogue
    addq $96, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size mm2, .-mm2
