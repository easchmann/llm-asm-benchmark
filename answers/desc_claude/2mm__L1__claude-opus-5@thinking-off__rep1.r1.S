    .text
    .globl mm2
    .type mm2, @function

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C,
#          double *D)
#
# rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta,
# r8=tmp, r9=A, then stack: B, C, D

mm2:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $128, %rsp              # locals live BELOW the pushed registers

    # After push %rbp and 5 pushes, incoming stack args are at:
    #   B = 16(%rbp), C = 24(%rbp), D = 32(%rbp)
    mov     16(%rbp), %r10          # B
    mov     24(%rbp), %r11          # C
    mov     32(%rbp), %rax          # D

    # Local slots relative to rsp (do not touch saved-register slots)
    #  0(%rsp): ni
    #  8(%rsp): nj
    # 16(%rsp): nk
    # 24(%rsp): nl
    # 32(%rsp): tmp
    # 40(%rsp): A
    # 48(%rsp): B
    # 56(%rsp): C
    # 64(%rsp): D
    # 72(%rsp): alpha
    # 80(%rsp): beta
    mov     %rdi, 0(%rsp)
    mov     %rsi, 8(%rsp)
    mov     %rdx, 16(%rsp)
    mov     %rcx, 24(%rsp)
    mov     %r8,  32(%rsp)
    mov     %r9,  40(%rsp)
    mov     %r10, 48(%rsp)
    mov     %r11, 56(%rsp)
    mov     %rax, 64(%rsp)
    vmovsd  %xmm0, 72(%rsp)
    vmovsd  %xmm1, 80(%rsp)

    #####################################################################
    # Phase 1: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
    #   i-k-j order: zero tmp row, then accumulate alpha*A[i][k] * B[k][:]
    #####################################################################

    mov     0(%rsp), %r15           # i counter = ni
    mov     32(%rsp), %r12          # tmp row pointer
    mov     40(%rsp), %r13          # A row pointer

.L1_i_loop:
    # ---- zero tmp row (nj doubles) ----
    mov     8(%rsp), %rcx           # nj
    mov     %r12, %rdi
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %ymm1, %ymm1, %ymm1
.L1_zero4:
    cmp     $4, %rcx
    jl      .L1_zero1
    vmovupd %ymm1, (%rdi)
    add     $32, %rdi
    sub     $4, %rcx
    jmp     .L1_zero4
.L1_zero1:
    test    %rcx, %rcx
    jle     .L1_zero_done
    vmovsd  %xmm0, (%rdi)
    add     $8, %rdi
    dec     %rcx
    jmp     .L1_zero1
.L1_zero_done:

    # ---- k loop ----
    mov     16(%rsp), %r14          # k counter = nk
    mov     48(%rsp), %rbx          # B row pointer (B + k*nj)
    xor     %r11, %r11              # byte offset into A row
.L1_k_loop:
    vmovsd  (%r13,%r11), %xmm2      # A[i][k]
    vmulsd  72(%rsp), %xmm2, %xmm2  # alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm3

    mov     8(%rsp), %rcx           # nj
    mov     %r12, %rdi              # tmp row
    mov     %rbx, %rsi              # B row

.L1_j16:
    cmp     $16, %rcx
    jl      .L1_j4
    vmovupd (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmovupd 96(%rsi), %ymm7
    vmovupd (%rdi), %ymm8
    vmovupd 32(%rdi), %ymm9
    vmovupd 64(%rdi), %ymm10
    vmovupd 96(%rdi), %ymm11
    vmulpd  %ymm3, %ymm4, %ymm4
    vmulpd  %ymm3, %ymm5, %ymm5
    vmulpd  %ymm3, %ymm6, %ymm6
    vmulpd  %ymm3, %ymm7, %ymm7
    vaddpd  %ymm4, %ymm8, %ymm8
    vaddpd  %ymm5, %ymm9, %ymm9
    vaddpd  %ymm6, %ymm10, %ymm10
    vaddpd  %ymm7, %ymm11, %ymm11
    vmovupd %ymm8, (%rdi)
    vmovupd %ymm9, 32(%rdi)
    vmovupd %ymm10, 64(%rdi)
    vmovupd %ymm11, 96(%rdi)
    add     $128, %rsi
    add     $128, %rdi
    sub     $16, %rcx
    jmp     .L1_j16

.L1_j4:
    cmp     $4, %rcx
    jl      .L1_j1
    vmovupd (%rsi), %ymm4
    vmovupd (%rdi), %ymm8
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm8, %ymm8
    vmovupd %ymm8, (%rdi)
    add     $32, %rsi
    add     $32, %rdi
    sub     $4, %rcx
    jmp     .L1_j4

.L1_j1:
    test    %rcx, %rcx
    jle     .L1_j_done
    vmovsd  (%rsi), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%rdi), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdi)
    add     $8, %rsi
    add     $8, %rdi
    dec     %rcx
    jmp     .L1_j1
.L1_j_done:

    # advance B row pointer by nj doubles
    mov     8(%rsp), %rax
    shl     $3, %rax
    add     %rax, %rbx
    add     $8, %r11
    dec     %r14
    jnz     .L1_k_loop

    # advance tmp row by nj, A row by nk
    mov     8(%rsp), %rax
    shl     $3, %rax
    add     %rax, %r12
    mov     16(%rsp), %rax
    shl     $3, %rax
    add     %rax, %r13
    dec     %r15
    jnz     .L1_i_loop

    #####################################################################
    # Phase 2: D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j]
    #   k ranges over nj (tmp is ni x nj, C is nj x nl)
    #####################################################################

    mov     0(%rsp), %r15           # i counter = ni
    mov     32(%rsp), %r12          # tmp row pointer
    mov     64(%rsp), %r13          # D row pointer

.L2_i_loop:
    # ---- scale D row by beta ----
    mov     24(%rsp), %rcx          # nl
    mov     %r13, %rdi
    vmovsd  80(%rsp), %xmm0         # beta
    vbroadcastsd %xmm0, %ymm1
.L2_scale4:
    cmp     $4, %rcx
    jl      .L2_scale1
    vmovupd (%rdi), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi)
    add     $32, %rdi
    sub     $4, %rcx
    jmp     .L2_scale4
.L2_scale1:
    test    %rcx, %rcx
    jle     .L2_scale_done
    vmovsd  (%rdi), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi)
    add     $8, %rdi
    dec     %rcx
    jmp     .L2_scale1
.L2_scale_done:

    # ---- k loop over nj ----
    mov     8(%rsp), %r14           # k counter = nj
    mov     56(%rsp), %rbx          # C row pointer (C + k*nl)
    xor     %r11, %r11              # byte offset into tmp row
.L2_k_loop:
    vmovsd  (%r12,%r11), %xmm2      # tmp[i][k]
    vbroadcastsd %xmm2, %ymm3

    mov     24(%rsp), %rcx          # nl
    mov     %r13, %rdi              # D row
    mov     %rbx, %rsi              # C row

.L2_j16:
    cmp     $16, %rcx
    jl      .L2_j4
    vmovupd (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmovupd 96(%rsi), %ymm7
    vmovupd (%rdi), %ymm8
    vmovupd 32(%rdi), %ymm9
    vmovupd 64(%rdi), %ymm10
    vmovupd 96(%rdi), %ymm11
    vmulpd  %ymm3, %ymm4, %ymm4
    vmulpd  %ymm3, %ymm5, %ymm5
    vmulpd  %ymm3, %ymm6, %ymm6
    vmulpd  %ymm3, %ymm7, %ymm7
    vaddpd  %ymm4, %ymm8, %ymm8
    vaddpd  %ymm5, %ymm9, %ymm9
    vaddpd  %ymm6, %ymm10, %ymm10
    vaddpd  %ymm7, %ymm11, %ymm11
    vmovupd %ymm8, (%rdi)
    vmovupd %ymm9, 32(%rdi)
    vmovupd %ymm10, 64(%rdi)
    vmovupd %ymm11, 96(%rdi)
    add     $128, %rsi
    add     $128, %rdi
    sub     $16, %rcx
    jmp     .L2_j16

.L2_j4:
    cmp     $4, %rcx
    jl      .L2_j1
    vmovupd (%rsi), %ymm4
    vmovupd (%rdi), %ymm8
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm8, %ymm8
    vmovupd %ymm8, (%rdi)
    add     $32, %rsi
    add     $32, %rdi
    sub     $4, %rcx
    jmp     .L2_j4

.L2_j1:
    test    %rcx, %rcx
    jle     .L2_j_done
    vmovsd  (%rsi), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%rdi), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdi)
    add     $8, %rsi
    add     $8, %rdi
    dec     %rcx
    jmp     .L2_j1
.L2_j_done:

    # advance C row pointer by nl doubles
    mov     24(%rsp), %rax
    shl     $3, %rax
    add     %rax, %rbx
    add     $8, %r11
    dec     %r14
    jnz     .L2_k_loop

    # advance tmp row by nj, D row by nl
    mov     8(%rsp), %rax
    shl     $3, %rax
    add     %rax, %r12
    mov     24(%rsp), %rax
    shl     $3, %rax
    add     %rax, %r13
    dec     %r15
    jnz     .L2_i_loop

    vzeroupper
    add     $128, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
