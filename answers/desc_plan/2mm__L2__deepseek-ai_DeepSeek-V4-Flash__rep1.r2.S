.globl mm2
.text

# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)

mm2:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp
    subq $88, %rsp

    # Save arguments
    movq %rdi, %rbx          # ni
    movq %rsi, %r12          # nj
    movq %rdx, %r13          # nk
    movq %rcx, %r14          # nl
    movq %r8, %r15           # tmp pointer

    # Stack memory layout (after subq $88):
    # 0(%rsp)   : B pointer
    # 8(%rsp)   : C pointer
    # 16(%rsp)  : D pointer
    # 24(%rsp)  : A pointer
    # 32(%rsp)  : alpha value
    # 40(%rsp)  : beta value
    # 48(%rsp)  : nj*8
    # 56(%rsp)  : nk*8
    # 64(%rsp)  : nl*8
    # 72(%rsp)  : current row pointer (tmp/A)
    # 80(%rsp)  : current D row pointer / tmp row pointer

    # Original stack offsets: B at 16(%rsp), C at 24(%rsp), D at 32(%rsp)
    # After 6 pushes + 88 sub: original +16 -> current+16+48 = 64? Let's compute:
    # Original rsp+8 = B, +16 = C, +24 = D
    # After 6 pushes (48 bytes) and subq $88, current rsp = original - 136
    # So B is at current+8+136 = current+144
    movq 144(%rsp), %rax     # B
    movq %rax, 0(%rsp)
    movq 152(%rsp), %rax     # C
    movq %rax, 8(%rsp)
    movq 160(%rsp), %rax     # D
    movq %rax, 16(%rsp)

    movsd %xmm0, 32(%rsp)    # alpha
    movsd %xmm1, 40(%rsp)    # beta
    movq %r9, 24(%rsp)       # A pointer

    # Compute strides
    movq %r12, %rax
    shlq $3, %rax
    movq %rax, 48(%rsp)      # nj*8

    movq %r13, %rax
    shlq $3, %rax
    movq %rax, 56(%rsp)      # nk*8

    movq %r14, %rax
    shlq $3, %rax
    movq %rax, 64(%rsp)      # nl*8

    # ---------- Phase 1: tmp = alpha * A * B ----------
    xorq %r9, %r9            # i = 0
.L1_outer_i:
    cmpq %rbx, %r9
    jge .L1_done_i

    # A row pointer = A + i*nk*8
    movq %r9, %rax
    imulq 56(%rsp), %rax
    addq 24(%rsp), %rax
    movq %rax, 72(%rsp)

    # tmp row pointer = tmp + i*nj*8
    movq %r9, %rax
    imulq 48(%rsp), %rax
    addq %r15, %rax
    movq %rax, 80(%rsp)

    # Vector loop over j (4 at a time)
    movq %r12, %r10
    shrq $2, %r10
    testq %r10, %r10
    je .L1_scalar_start
    xorq %r11, %r11          # j_block index

.L1_vec_jloop:
    vxorpd %ymm0, %ymm0, %ymm0
    movq 72(%rsp), %rax      # A row base
    xorq %rdx, %rdx          # k = 0
    movq %r11, %rsi
    shlq $5, %rsi            # j*8 = (j_block*4)*8 = j_block*32
    movq 0(%rsp), %rcx       # B base
    addq %rsi, %rcx          # B + j*8

.L1_vec_kloop:
    movsd (%rax), %xmm2
    vbroadcastsd %xmm2, %ymm3
    vmovupd (%rcx), %ymm4
    vfmadd231pd %ymm3, %ymm4, %ymm0
    
    addq $8, %rax            # next A[i][k]
    addq 48(%rsp), %rcx      # next B[k+1][j] row
    incq %rdx
    cmpq %r13, %rdx
    jl .L1_vec_kloop

    # scale by alpha
    movsd 32(%rsp), %xmm5
    vbroadcastsd %xmm5, %ymm5
    vmulpd %ymm5, %ymm0, %ymm0

    # store to tmp[i][j..j+3]
    movq 80(%rsp), %rax
    addq %rsi, %rax
    vmovupd %ymm0, (%rax)

    incq %r11
    cmpq %r10, %r11
    jl .L1_vec_jloop

.L1_scalar_start:
    # scalar tail for j
    movq %r12, %rax
    andq $3, %rax
    movq %r12, %r10
    subq %rax, %r10
    cmpq %r12, %r10
    jge .L1_next_i

.L1_scalar_jloop:
    vxorpd %xmm0, %xmm0, %xmm0
    movq 72(%rsp), %rax
    xorq %rdx, %rdx
    movq %r10, %rdi
    shlq $3, %rdi
    movq 0(%rsp), %rcx
    addq %rdi, %rcx

.L1_scalar_kloop:
    movsd (%rax), %xmm1
    movsd (%rcx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    addq $8, %rax
    addq 48(%rsp), %rcx
    incq %rdx
    cmpq %r13, %rdx
    jl .L1_scalar_kloop

    mulsd 32(%rsp), %xmm0
    movq 80(%rsp), %rax
    addq %rdi, %rax
    movsd %xmm0, (%rax)

    incq %r10
    cmpq %r12, %r10
    jl .L1_scalar_jloop

.L1_next_i:
    incq %r9
    jmp .L1_outer_i
.L1_done_i:

    # ---------- Phase 2: D = tmp * C + beta * D ----------
    xorq %r9, %r9
.L2_outer_i:
    cmpq %rbx, %r9
    jge .L2_done_i

    # tmp row pointer
    movq %r9, %rax
    imulq 48(%rsp), %rax
    addq %r15, %rax
    movq %rax, 72(%rsp)

    # D row pointer
    movq %r9, %rax
    imulq 64(%rsp), %rax
    addq 16(%rsp), %rax
    movq %rax, 80(%rsp)

    # Vector loop over l (4 at a time)
    movq %r14, %r10
    shrq $2, %r10
    testq %r10, %r10
    je .L2_scalar_start
    xorq %r11, %r11

.L2_vec_lloop:
    vxorpd %ymm0, %ymm0, %ymm0
    movq 72(%rsp), %rax      # tmp row base
    xorq %rdx, %rdx          # j = 0
    movq %r11, %rsi
    shlq $5, %rsi            # l*8 = (block)*32
    movq 8(%rsp), %rcx       # C base
    addq %rsi, %rcx          # C + l*8

.L2_vec_jloop:
    movsd (%rax), %xmm2
    vbroadcastsd %xmm2, %ymm3
    vmovupd (%rcx), %ymm4
    vfmadd231pd %ymm3, %ymm4, %ymm0
    
    addq $8, %rax            # next tmp[i][j]
    addq 64(%rsp), %rcx      # next C[j+1][l]
    incq %rdx
    cmpq %r12, %rdx
    jl .L2_vec_jloop

    # D[i][l..l+3] = acc + beta * D_old[i][l..l+3]
    movq 80(%rsp), %rax
    addq %rsi, %rax
    vmovupd (%rax), %ymm5
    movsd 40(%rsp), %xmm6
    vbroadcastsd %xmm6, %ymm6
    vmulpd %ymm6, %ymm5, %ymm5
    vaddpd %ymm0, %ymm5, %ymm0
    vmovupd %ymm0, (%rax)

    incq %r11
    cmpq %r10, %r11
    jl .L2_vec_lloop

.L2_scalar_start:
    # scalar tail for l
    movq %r14, %rax
    andq $3, %rax
    movq %r14, %r10
    subq %rax, %r10
    cmpq %r14, %r10
    jge .L2_next_i

.L2_scalar_lloop:
    vxorpd %xmm0, %xmm0, %xmm0
    movq 72(%rsp), %rax
    xorq %rdx, %rdx
    movq %r10, %rdi
    shlq $3, %rdi
    movq 8(%rsp), %rcx
    addq %rdi, %rcx

.L2_scalar_jloop:
    movsd (%rax), %xmm1
    movsd (%rcx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    addq $8, %rax
    addq 64(%rsp), %rcx
    incq %rdx
    cmpq %r12, %rdx
    jl .L2_scalar_jloop

    movq 80(%rsp), %rax
    addq %rdi, %rax
    movsd (%rax), %xmm3
    mulsd 40(%rsp), %xmm3
    addsd %xmm0, %xmm3
    movsd %xmm3, (%rax)

    incq %r10
    cmpq %r14, %r10
    jl .L2_scalar_lloop

.L2_next_i:
    incq %r9
    jmp .L2_outer_i
.L2_done_i:

    # Epilogue
    addq $88, %rsp
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
