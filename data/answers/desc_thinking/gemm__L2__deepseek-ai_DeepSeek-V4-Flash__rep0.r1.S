    .text
    .globl gemm
    .type gemm, @function

gemm:
    # System V calling convention:
    # rdi = ni, rsi = nj, rdx = nk
    # xmm0 = alpha, xmm1 = beta
    # rcx = C, r8 = A, r9 = B

    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    movq %rdi, %r10          # ni
    movq %rsi, %r11          # nj
    movq %rdx, %r12          # nk

    vbroadcastsd %xmm0, %ymm10   # alpha
    vbroadcastsd %xmm1, %ymm11   # beta

    xorq %r13, %r13             # i = 0
.Li_loop:
    cmpq %r10, %r13
    jge .Ldone

    # A_row = A + i*nk
    movq %r13, %rax
    imulq %r12, %rax
    leaq (%r8,%rax,8), %rbx     # A_row

    # C_row = C + i*nj
    movq %r13, %rax
    imulq %r11, %rax
    leaq (%rcx,%rax,8), %rbp    # C_row

    xorq %r14, %r14             # j = 0
.Lj_loop:
    cmpq %r11, %r14
    jge .Lnext_i

    # How many columns left?
    movq %r11, %rax
    subq %r14, %rax
    cmpq $4, %rax
    jl .Lscalar_j

    # ---- Vector path: process 4 columns at once ----
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3
    vxorpd %ymm4, %ymm4, %ymm4
    vxorpd %ymm5, %ymm5, %ymm5
    vxorpd %ymm6, %ymm6, %ymm6
    vxorpd %ymm7, %ymm7, %ymm7

    # B_col = B + j*nk
    movq %r14, %rax
    imulq %r12, %rax
    leaq (%r9,%rax,8), %r15     # B_col

    xorq %rsi, %rsi             # k = 0
.Lk_loop_vec:
    cmpq %r12, %rsi
    jge .Lvec_done

    # Load A[i][k] and broadcast
    movsd (%rbx,%rsi,8), %xmm8
    vbroadcastsd %xmm8, %ymm8

    # Load 4 B values: B[k][j..j+3]
    vmovupd (%r15,%rsi,8), %ymm9

    vfmadd231pd %ymm8, %ymm9, %ymm0

    incq %rsi
    jmp .Lk_loop_vec

.Lvec_done:
    # Compute C pointer = C_row + j*8
    movq %r14, %rax
    shlq $3, %rax
    leaq (%rbp,%rax), %rdx

    vmovupd (%rdx), %ymm1       # C[j..j+3]

    vmulpd %ymm10, %ymm0, %ymm0 # alpha * sum
    vmulpd %ymm11, %ymm1, %ymm1 # beta * C
    vaddpd %ymm0, %ymm1, %ymm0

    vmovupd %ymm0, (%rdx)

    addq $4, %r14
    jmp .Lj_loop

.Lscalar_j:
    # ---- Scalar path for remaining columns ----
    # B_col = B + j*nk
    movq %r14, %rax
    imulq %r12, %rax
    leaq (%r9,%rax,8), %r15

    # C_ptr = C_row + j*8
    movq %r14, %rax
    shlq $3, %rax
    leaq (%rbp,%rax), %rdx

    xorq %rsi, %rsi             # k = 0
    vxorpd %ymm0, %ymm0, %ymm0  # sum (in xmm0)

.Lk_loop_scalar:
    cmpq %r12, %rsi
    jge .Lscalar_done

    movsd (%rbx,%rsi,8), %xmm8  # A[i][k]
    movsd (%r15,%rsi,8), %xmm9  # B[k][j]
    vmulsd %xmm8, %xmm9, %xmm7
    vaddsd %xmm7, %xmm0, %xmm0

    incq %rsi
    jmp .Lk_loop_scalar

.Lscalar_done:
    movsd (%rdx), %xmm1         # C[j]
    vmulsd %xmm10, %xmm0, %xmm0 # alpha * sum
    vmulsd %xmm11, %xmm1, %xmm1 # beta * C
    vaddsd %xmm0, %xmm1, %xmm0
    movsd %xmm0, (%rdx)

    incq %r14
    jmp .Lj_loop

.Lnext_i:
    incq %r13
    jmp .Li_loop

.Ldone:
    vzeroupper
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size gemm, .-gemm
