    .text
    .globl gemm
    .type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
# rcx = C, r8 = A, r9 = B
#
# Step 1: C *= beta   (flat sweep over ni*nj doubles)
# Step 2: for i, for k: t = alpha*A[i*nk+k]; C[i*nj+..] += t * B[k*nj+..]
#
# Stack frame layout (after prologue):
#   rbp-8   = saved rbx
#   rbp-16  = saved r12
#   rbp-24  = saved r13
#   rbp-32  = saved r14
#   rbp-40  = saved r15
#   rbp-56  = alpha scratch
#   rbp-64  = nj & ~15
#   rbp-72  = nj & ~3
#   (64 bytes reserved below rbp-40)

gemm:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $64, %rsp

    vmovsd  %xmm0, -56(%rbp)        # save alpha (scalar)

    mov     %rdi, %r10              # ni
    mov     %rsi, %r11              # nj
    mov     %rdx, %r12              # nk
    mov     %rcx, %r13              # C
    mov     %r8,  %r14              # A
    mov     %r9,  %r15              # B

    # ---------------------------------------------------------------
    # Step 1: C = beta * C
    # ---------------------------------------------------------------
    vbroadcastsd %xmm1, %ymm15      # beta

    mov     %r10, %rax
    imul    %r11, %rax              # n = ni*nj
    mov     %r13, %rbx              # p = C
    xor     %rcx, %rcx              # i = 0

    mov     %rax, %rdx
    and     $-16, %rdx
    jmp     .Lb16_test
    .p2align 4
.Lb16_body:
    vmulpd    (%rbx,%rcx,8), %ymm15, %ymm0
    vmulpd  32(%rbx,%rcx,8), %ymm15, %ymm1
    vmulpd  64(%rbx,%rcx,8), %ymm15, %ymm2
    vmulpd  96(%rbx,%rcx,8), %ymm15, %ymm3
    vmovupd %ymm0,   (%rbx,%rcx,8)
    vmovupd %ymm1, 32(%rbx,%rcx,8)
    vmovupd %ymm2, 64(%rbx,%rcx,8)
    vmovupd %ymm3, 96(%rbx,%rcx,8)
    add     $16, %rcx
.Lb16_test:
    cmp     %rdx, %rcx
    jb      .Lb16_body

    mov     %rax, %rdx
    and     $-4, %rdx
    jmp     .Lb4_test
    .p2align 4
.Lb4_body:
    vmulpd    (%rbx,%rcx,8), %ymm15, %ymm0
    vmovupd %ymm0,   (%rbx,%rcx,8)
    add     $4, %rcx
.Lb4_test:
    cmp     %rdx, %rcx
    jb      .Lb4_body

    jmp     .Lb1_test
    .p2align 4
.Lb1_body:
    vmovsd    (%rbx,%rcx,8), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0,   (%rbx,%rcx,8)
    add     $1, %rcx
.Lb1_test:
    cmp     %rax, %rcx
    jb      .Lb1_body

    # ---------------------------------------------------------------
    # Step 2: C += alpha * A * B
    # ---------------------------------------------------------------
    vbroadcastsd -56(%rbp), %ymm14  # alpha (all lanes)

    # Precompute loop bounds for the j loop over nj elements:
    mov     %r11, %r8               # nj16 = nj & ~15
    and     $-16, %r8
    mov     %r11, %r9               # nj4  = nj & ~3
    and     $-4, %r9
    mov     %r8, -64(%rbp)
    mov     %r9, -72(%rbp)

    mov     %r13, %rbx              # Crow = C  (row i of C)
    mov     %r14, %rsi              # Arow = A  (row i of A)
    xor     %r13, %r13              # i = 0  (r13 reused as counter)

    .p2align 4
.Li_loop:
    cmp     %r10, %r13
    jae     .Ldone

    mov     %r15, %rdi              # Brow = B (row k of B)
    xor     %rcx, %rcx              # k = 0

    .p2align 4
.Lk_loop:
    cmp     %r12, %rcx
    jae     .Lk_done

    vbroadcastsd (%rsi,%rcx,8), %ymm13      # A[i][k]
    vmulpd  %ymm14, %ymm13, %ymm13          # t = alpha * A[i][k]

    xor     %rax, %rax                      # j = 0
    mov     -64(%rbp), %rdx                 # nj16
    jmp     .Lj16_test
    .p2align 4
.Lj16_body:
    vmulpd    (%rdi,%rax,8), %ymm13, %ymm0
    vmulpd  32(%rdi,%rax,8), %ymm13, %ymm1
    vmulpd  64(%rdi,%rax,8), %ymm13, %ymm2
    vmulpd  96(%rdi,%rax,8), %ymm13, %ymm3
    vaddpd    (%rbx,%rax,8), %ymm0, %ymm0
    vaddpd  32(%rbx,%rax,8), %ymm1, %ymm1
    vaddpd  64(%rbx,%rax,8), %ymm2, %ymm2
    vaddpd  96(%rbx,%rax,8), %ymm3, %ymm3
    vmovupd %ymm0,   (%rbx,%rax,8)
    vmovupd %ymm1, 32(%rbx,%rax,8)
    vmovupd %ymm2, 64(%rbx,%rax,8)
    vmovupd %ymm3, 96(%rbx,%rax,8)
    add     $16, %rax
.Lj16_test:
    cmp     %rdx, %rax
    jb      .Lj16_body

    mov     -72(%rbp), %rdx                 # nj4
    jmp     .Lj4_test
    .p2align 4
.Lj4_body:
    vmulpd    (%rdi,%rax,8), %ymm13, %ymm0
    vaddpd    (%rbx,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0,   (%rbx,%rax,8)
    add     $4, %rax
.Lj4_test:
    cmp     %rdx, %rax
    jb      .Lj4_body

    jmp     .Lj1_test
    .p2align 4
.Lj1_body:
    vmovsd    (%rdi,%rax,8), %xmm0
    vmulsd  %xmm13, %xmm0, %xmm0
    vaddsd    (%rbx,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0,   (%rbx,%rax,8)
    add     $1, %rax
.Lj1_test:
    cmp     %r11, %rax
    jb      .Lj1_body

    # advance Brow to next row of B
    lea     (%rdi,%r11,8), %rdi
    inc     %rcx
    jmp     .Lk_loop

.Lk_done:
    lea     (%rbx,%r11,8), %rbx             # Crow += nj
    lea     (%rsi,%r12,8), %rsi             # Arow += nk
    inc     %r13
    jmp     .Li_loop

.Ldone:
    vzeroupper
    add     $64, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
