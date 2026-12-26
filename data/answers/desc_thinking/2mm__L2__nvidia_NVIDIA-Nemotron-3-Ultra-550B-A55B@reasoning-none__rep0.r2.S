.text
.align 16
.globl mm2
.type mm2, @function

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C,
#          double *D)
mm2:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    subq    $32, %rsp
    andq    $-32, %rsp

    # Save arguments into callee-saved registers
    movq    %rdi, %r13    # ni
    movq    %rsi, %r14    # nj
    movq    %rdx, %r15    # nk
    movq    %rcx, %rbp    # nl
    movq    %r8,  %r12    # tmp
    movq    %r9,  %rbx    # A
    movq    16(%rsp), %r11 # B (7th arg on stack)
    movq    24(%rsp), %r10 # C (8th arg)
    movq    32(%rsp), %r9  # D (9th arg)

    # Save alpha and beta on stack
    movsd   %xmm0, 16(%rsp)   # alpha
    movsd   %xmm1, 24(%rsp)   # beta

    # Broadcast alpha and beta to YMM
    vbroadcastsd 16(%rsp),  %ymm6   # alpha
    vbroadcastsd 24(%rsp),  %ymm7   # beta

    # ------------------------------------------------------------
    # Step 1: tmp = alpha * A * B   (tmp is ni x nj)
    # ------------------------------------------------------------
    xorq    %rax, %rax            # i = 0
.loop_i_outer:
    # Zero tmp row i (nj elements)
    leaq    (%r12,%rax,8), %rsi   # tmp + i*nj
    xorq    %rdx, %rdx            # j = 0
.zero_j_vec:
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%rdx,8)
    addq    $4, %rdx
    cmpq    %r14, %rdx
    jb      .zero_j_vec
.zero_j_rem:
    cmpq    %r14, %rdx
    jge     .zero_done
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%rdx,8)
    incq    %rdx
    jmp     .zero_j_rem
.zero_done:

    # Compute A_row = A + i * nk
    imulq   %r15, %rax, %rcx      # rcx = i * nk
    leaq    (%rbx,%rcx,8), %r8    # r8 = A_row

    # k-loop
    xorq    %rcx, %rcx            # k = 0
.loop_k:
    # Load A[i*nk + k] broadcast
    vbroadcastsd (%r8,%rcx,8), %ymm5

    # B_row = B + k * nj
    imulq   %r14, %rcx, %rdx      # rdx = k * nj
    leaq    (%r11,%rdx,8), %rdi   # rdi = B_row

    # Vectorized j-loop
    xorq    %rdx, %rdx            # j = 0
.loop_j_vec:
    vmovupd (%rdi,%rdx,8), %ymm0      # load B[k][j:j+3]
    vmovupd (%rsi,%rdx,8), %ymm1      # load tmp[i][j:j+3]
    vfmadd231pd %ymm5, %ymm0, %ymm1   # tmp += A_ik * B_kj
    vmovupd %ymm1, (%rsi,%rdx,8)      # store tmp
    addq    $4, %rdx
    cmpq    %r14, %rdx
    jb      .loop_j_vec

    # Remainder j-loop
    cmpq    %r14, %rdx
    jge     .k_loop_inc
.loop_j_rem:
    vmovsd  (%rdi,%rdx,8), %xmm0      # load B[k][j]
    vmovsd  (%rsi,%rdx,8), %xmm1      # load tmp[i][j]
    vfmadd231sd %xmm5, %xmm0, %xmm1   # tmp += A_ik * B_kj
    vmovsd  %xmm1, (%rsi,%rdx,8)      # store tmp
    incq    %rdx
    cmpq    %r14, %rdx
    jne     .loop_j_rem

.k_loop_inc:
    incq    %rcx
    cmpq    %r15, %rcx
    jne     .loop_k

    # Multiply tmp row by alpha
    xorq    %rdx, %rdx            # j = 0
.mul_alpha_vec:
    vmovupd (%rsi,%rdx,8), %ymm0
    vmulpd  %ymm6, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%rdx,8)
    addq    $4, %rdx
    cmpq    %r14, %rdx
    jb      .mul_alpha_vec
.mul_alpha_rem:
    cmpq    %r14, %rdx
    jge     .next_i
    vmovsd  (%rsi,%rdx,8), %xmm0
    vmulsd  %xmm6, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%rdx,8)
    incq    %rdx
    jmp     .mul_alpha_rem

.next_i:
    incq    %rax
    cmpq    %r13, %rax
    jne     .loop_i_outer

    # ------------------------------------------------------------
    # Step 2: D = tmp * C + beta * D   (D is ni x nl)
    # ------------------------------------------------------------
    xorq    %rax, %rax            # i = 0
.loop_i_D:
    # D_row = D + i * nl
    imulq   %rbp, %rax, %rcx      # rcx = i * nl
    leaq    (%r9,%rcx,8), %rdi    # rdi = D_row

    # tmp_row = tmp + i * nj
    imulq   %r14, %rax, %rcx      # rcx = i * nj
    leaq    (%r12,%rcx,8), %rsi   # rsi = tmp_row

    # l-loop
    xorq    %rcx, %rcx            # l = 0
.loop_l:
    # Zero accumulator
    vxorpd  %ymm0, %ymm0, %ymm0   # ymm0 = 0

    # j-loop
    xorq    %rdx, %rdx            # j = 0
.loop_j_D_vec:
    vmovupd (%rsi,%rdx,8), %ymm1      # tmp[i][j:j+3]
    # C is nj x nl, row-major: C[j*nl + l]
    # Compute C + j * nl + l
    imulq   %rbp, %rdx, %r8           # r8 = j * nl
    leaq    (%r10,%r8,8), %r8         # r8 = C_row_j
    vmovupd (%r8,%rcx,8), %ymm2       # C[j][l:l+3]
    vfmadd231pd %ymm1, %ymm2, %ymm0   # acc += tmp * C
    addq    $4, %rdx
    cmpq    %r14, %rdx
    jb      .loop_j_D_vec

    # Remainder j-loop
    cmpq    %r14, %rdx
    jge     .store_D
.loop_j_D_rem:
    vmovsd  (%rsi,%rdx,8), %xmm1      # tmp[i][j]
    imulq   %rbp, %rdx, %r8           # r8 = j * nl
    leaq    (%r10,%r8,8), %r8         # r8 = C_row_j
    vmovsd  (%r8,%rcx,8), %xmm2       # C[j][l]
    vfmadd231sd %xmm1, %xmm2, %xmm0   # acc += tmp * C
    incq    %rdx
    cmpq    %r14, %rdx
    jne     .loop_j_D_rem

.store_D:
    # D[i][l] = beta * D[i][l] + acc
    vmovupd (%rdi,%rcx,8), %ymm1      # load D[i][l:l+3]
    vfmadd231pd %ymm7, %ymm1, %ymm0   # acc = beta*D + acc
    vmovupd %ymm0, (%rdi,%rcx,8)      # store D

    addq    $4, %rcx
    cmpq    %rbp, %rcx
    jb      .loop_l

    # Remainder l-loop
    cmpq    %rbp, %rcx
    jge     .next_i_D
.loop_l_rem:
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rdx, %rdx
.loop_j_D_rem2:
    vmovsd  (%rsi,%rdx,8), %xmm1
    imulq   %rbp, %rdx, %r8
    leaq    (%r10,%r8,8), %r8
    vmovsd  (%r8,%rcx,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0
    incq    %rdx
    cmpq    %r14, %rdx
    jne     .loop_j_D_rem2
    vmovsd  (%rdi,%rcx,8), %xmm1
    vfmadd231sd %xmm7, %xmm1, %xmm0
    vmovsd  %xmm0, (%rdi,%rcx,8)
    incq    %rcx
    cmpq    %rbp, %rcx
    jne     .loop_l_rem

.next_i_D:
    incq    %rax
    cmpq    %r13, %rax
    jne     .loop_i_D

    # Epilogue
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
