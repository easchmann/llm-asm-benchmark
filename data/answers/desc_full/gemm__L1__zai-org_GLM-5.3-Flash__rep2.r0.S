    .text
    .globl gemm
    .p2align 4
gemm:
    # void gemm(long ni, long nj, long nk, double alpha, double beta,
    #           double *C, const double *A, const double *B)
    # rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta
    # rcx = C, r8 = A, r9 = B
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub  rsp, 24

    mov  r12, rdi                 # r12 = ni
    mov  r13, rsi                 # r13 = nj
    mov  r14, rdx                 # r14 = nk
    mov  r15, rcx                 # r15 = C (base, then row ptr)
    mov  rbx, r8                  # rbx = A (row ptr, advanced per row)

    # strides in bytes
    sal  rsi, 3                   # nj * 8
    mov  [rsp], rsi               # [rsp]     = C/B row stride
    sal  rdx, 3                   # nk * 8
    mov  [rsp + 8], rdx           # [rsp + 8] = A row stride

    mov  rbp, r9                  # rbp = B base

    # keep scalars in registers:
    # xmm8 = alpha, xmm9 = beta, ymm10 = beta broadcast to 4 lanes
    vmovapd xmm8, xmm0
    vmovapd xmm9, xmm1
    vbroadcastsd ymm10, xmm9

.row_loop:
    # ---------------------------------------------------------------
    # Step 1: C[i][j] = beta * C[i][j] for all j
    # ---------------------------------------------------------------
    mov  rax, r15                 # rax = &C[i][0]
    mov  rdi, r13                 # j count
.scale_vec:
    cmp  rdi, 4
    jl   .scale_tail
    vmovupd ymm0, [rax]
    vmulpd ymm0, ymm0, ymm10
    vmovupd [rax], ymm0
    add  rax, 32
    sub  rdi, 4
    jmp  .scale_vec
.scale_tail:
    test rdi, rdi
    jz   .scale_done
    vmulsd xmm0, xmm9, [rax]
    vmovsd [rax], xmm0
    add  rax, 8
    dec  rdi
    jmp  .scale_tail
.scale_done:

    # ---------------------------------------------------------------
    # Step 2: for k = 0..nk-1:
    #           C[i][j] += (alpha * A[i][k]) * B[k][j]   for all j
    # ---------------------------------------------------------------
    mov  rcx, r14                 # k count
    mov  rax, rbx                 # rax = &A[i][0]
    mov  rdx, rbp                 # rdx = B base (will walk rows)
.k_loop:
    vmulsd xmm0, xmm8, [rax]      # s = alpha * A[i][k]
    vbroadcastsd ymm1, xmm0       # ymm1 = s in all lanes
    mov  rsi, rdx                 # rsi = &B[k][0]
    mov  r11, r15                 # r11 = &C[i][0]
    mov  rdi, r13                 # j count
.j_vec:
    cmp  rdi, 4
    jl   .j_tail
    vmovupd ymm2, [rsi]           # B[k][j..j+3]
    vmovupd ymm3, [r11]           # C[i][j..j+3]
    vfmadd231pd ymm3, ymm1, ymm2  # C += s * B
    vmovupd [r11], ymm3
    add  rsi, 32
    add  r11, 32
    sub  rdi, 4
    jmp  .j_vec
.j_tail:
    test rdi, rdi
    jz   .j_next
    vmulsd xmm2, xmm1, [rsi]      # s * B[k][j]
    vmovsd xmm3, [r11]            # C[i][j]
    vaddsd xmm3, xmm3, xmm2
    vmovsd [r11], xmm3
    add  rsi, 8
    add  r11, 8
    dec  rdi
    jmp  .j_tail
.j_next:
    add  rax, 8                   # next A[i][k]
    add  rdx, [rsp]               # next B row (stride nj*8)
    dec  rcx
    jnz  .k_loop

    # advance to next row of A and C
    add  rbx, [rsp + 8]           # A row stride = nk*8
    add  r15, [rsp]               # C row stride = nj*8
    dec  r12
    jnz  .row_loop

    add  rsp, 24
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret
    .size gemm, . - gemm
