    .text
    .globl mm3
    .type mm3, @function

mm3:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Save all pointer arguments on stack to free registers
    sub $64, %rsp
    mov %r12, 0(%rsp)      # A
    mov %r13, 8(%rsp)      # B
    mov %r9,  16(%rsp)     # E
    mov %r14, 24(%rsp)     # F
    mov %r15, 32(%rsp)     # C
    mov %r10, 40(%rsp)     # D
    mov %r11, 48(%rsp)     # G

    # ------------------------------------------------------------------
    # 1. Compute E = A * B   (A: ni x nk, B: nk x nj, E: ni x nj)
    # ------------------------------------------------------------------
    mov 0(%rsp), %r12      # A
    mov 8(%rsp), %r13      # B
    mov 16(%rsp), %r14     # E

    xor %eax, %eax         # i = 0
.L_loop_i_E:
    cmp %rdi, %rax         # ni - i
    jge .L_done_E

    # rowA = A + i*nk
    mov %rax, %r9
    imul %rdx, %r9         # i*nk
    lea (%r12,%r9,8), %r9  # r9 = &A[i*nk]

    # baseE = E + i*nj
    mov %rax, %r10
    imul %rsi, %r10        # i*nj
    lea (%r14,%r10,8), %r10 # r10 = &E[i*nj]

    xor %ebx, %ebx         # jj = 0
.L_loop_j_E:
    cmp %rsi, %rbx
    jge .L_next_i_E        # exit if jj >= nj

    # Check if nj - jj >= 4
    mov %rsi, %r11
    sub %rbx, %r11         # remaining = nj - jj
    cmp $4, %r11
    jl .L_scalar_j_E

    # Vector block: process 4 columns at once
    vxorpd %ymm0, %ymm0, %ymm0
    xor %r15d, %r15d       # k = 0
.L_loop_k_E:
    cmp %rdx, %r15         # nk - k
    jge .L_store_vec_E

    vbroadcastsd (%r9,%r15,8), %ymm1    # A[i][k]
    mov %r15, %r11
    imul %rsi, %r11        # k*nj
    add %rbx, %r11
    vmovupd (%r13,%r11,8), %ymm2        # B[k][jj..jj+3]
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm0, %ymm2, %ymm0
    inc %r15
    jmp .L_loop_k_E

.L_store_vec_E:
    vmovupd %ymm0, (%r10,%rbx,8)
    add $4, %rbx
    jmp .L_loop_j_E

.L_scalar_j_E:
.L_scalar_loop_j_E:
    cmp %rsi, %rbx
    jge .L_next_i_E
    vxorpd %xmm0, %xmm0, %xmm0
    xor %r15d, %r15d
.L_scalar_k_E:
    cmp %rdx, %r15
    jge .L_store_scalar_E
    movsd (%r9,%r15,8), %xmm1
    mov %r15, %r11
    imul %rsi, %r11
    add %rbx, %r11
    movsd (%r13,%r11,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm0, %xmm2
    movapd %xmm2, %xmm0
    inc %r15
    jmp .L_scalar_k_E
.L_store_scalar_E:
    movsd %xmm0, (%r10,%rbx,8)
    inc %rbx
    jmp .L_scalar_loop_j_E

.L_next_i_E:
    inc %rax
    jmp .L_loop_i_E
.L_done_E:

    # ------------------------------------------------------------------
    # 2. Compute F = C * D   (C: nj x nm, D: nm x nl, F: nj x nl)
    # ------------------------------------------------------------------
    mov 32(%rsp), %r12     # C
    mov 40(%rsp), %r13     # D
    mov 24(%rsp), %r14     # F

    xor %eax, %eax         # i = 0
.L_loop_i_F:
    cmp %rsi, %rax         # nj - i
    jge .L_done_F

    # rowC = C + i*nm
    mov %rax, %r9
    imul %r8, %r9          # i*nm
    lea (%r12,%r9,8), %r9  # r9 = &C[i*nm]

    # baseF = F + i*nl
    mov %rax, %r10
    imul %rcx, %r10        # i*nl
    lea (%r14,%r10,8), %r10 # r10 = &F[i*nl]

    xor %ebx, %ebx         # jj = 0 (column index of F)
.L_loop_j_F:
    cmp %rcx, %rbx
    jge .L_next_i_F

    # Check if nl - jj >= 4
    mov %rcx, %r11
    sub %rbx, %r11
    cmp $4, %r11
    jl .L_scalar_j_F

    vxorpd %ymm0, %ymm0, %ymm0
    xor %r15d, %r15d       # k = 0
.L_loop_k_F:
    cmp %r8, %r15          # nm - k
    jge .L_store_vec_F

    vbroadcastsd (%r9,%r15,8), %ymm1    # C[i][k]
    mov %r15, %r11
    imul %rcx, %r11        # k*nl
    add %rbx, %r11
    vmovupd (%r13,%r11,8), %ymm2        # D[k][jj..jj+3]
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm0, %ymm2, %ymm0
    inc %r15
    jmp .L_loop_k_F

.L_store_vec_F:
    vmovupd %ymm0, (%r10,%rbx,8)
    add $4, %rbx
    jmp .L_loop_j_F

.L_scalar_j_F:
.L_scalar_loop_j_F:
    cmp %rcx, %rbx
    jge .L_next_i_F
    vxorpd %xmm0, %xmm0, %xmm0
    xor %r15d, %r15d
.L_scalar_k_F:
    cmp %r8, %r15
    jge .L_store_scalar_F
    movsd (%r9,%r15,8), %xmm1
    mov %r15, %r11
    imul %rcx, %r11
    add %rbx, %r11
    movsd (%r13,%r11,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm0, %xmm2
    movapd %xmm2, %xmm0
    inc %r15
    jmp .L_scalar_k_F
.L_store_scalar_F:
    movsd %xmm0, (%r10,%rbx,8)
    inc %rbx
    jmp .L_scalar_loop_j_F

.L_next_i_F:
    inc %rax
    jmp .L_loop_i_F
.L_done_F:

    # ------------------------------------------------------------------
    # 3. Compute G = E * F   (E: ni x nj, F: nj x nl, G: ni x nl)
    # ------------------------------------------------------------------
    mov 16(%rsp), %r12     # E
    mov 24(%rsp), %r13     # F
    mov 48(%rsp), %r14     # G

    xor %eax, %eax         # i = 0
.L_loop_i_G:
    cmp %rdi, %rax         # ni - i
    jge .L_done_G

    # rowE = E + i*nj
    mov %rax, %r9
    imul %rsi, %r9         # i*nj
    lea (%r12,%r9,8), %r9  # r9 = &E[i*nj]

    # baseG = G + i*nl
    mov %rax, %r10
    imul %rcx, %r10        # i*nl
    lea (%r14,%r10,8), %r10 # r10 = &G[i*nl]

    xor %ebx, %ebx         # l = 0 (column index)
.L_loop_l_G:
    cmp %rcx, %rbx
    jge .L_next_i_G

    # Check if nl - l >= 4
    mov %rcx, %r11
    sub %rbx, %r11
    cmp $4, %r11
    jl .L_scalar_l_G

    vxorpd %ymm0, %ymm0, %ymm0
    xor %r15d, %r15d       # j = 0 (inner over nj)
.L_loop_j_G:
    cmp %rsi, %r15         # nj - j
    jge .L_store_vec_G

    vbroadcastsd (%r9,%r15,8), %ymm1    # E[i][j]
    mov %r15, %r11
    imul %rcx, %r11        # j*nl
    add %rbx, %r11
    vmovupd (%r13,%r11,8), %ymm2        # F[j][l..l+3]
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm0, %ymm2, %ymm0
    inc %r15
    jmp .L_loop_j_G

.L_store_vec_G:
    vmovupd %ymm0, (%r10,%rbx,8)
    add $4, %rbx
    jmp .L_loop_l_G

.L_scalar_l_G:
.L_scalar_loop_l_G:
    cmp %rcx, %rbx
    jge .L_next_i_G
    vxorpd %xmm0, %xmm0, %xmm0
    xor %r15d, %r15d
.L_scalar_j_G:
    cmp %rsi, %r15
    jge .L_store_scalar_G
    movsd (%r9,%r15,8), %xmm1
    mov %r15, %r11
    imul %rcx, %r11
    add %rbx, %r11
    movsd (%r13,%r11,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm0, %xmm2
    movapd %xmm2, %xmm0
    inc %r15
    jmp .L_scalar_j_G
.L_store_scalar_G:
    movsd %xmm0, (%r10,%rbx,8)
    inc %rbx
    jmp .L_scalar_loop_l_G

.L_next_i_G:
    inc %rax
    jmp .L_loop_i_G
.L_done_G:

    # Epilogue
    add $64, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size mm3, .-mm3
