    .text
    .globl gemm
    .type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
# rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, rcx=C, r8=A, r9=B

gemm:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save scalars
    mov     %rdi, %r10          # ni
    mov     %rsi, %r11          # nj
    mov     %rdx, %r12          # nk
    mov     %rcx, %r13          # C
    mov     %r8,  %r14          # A
    mov     %r9,  %r15          # B

    # alpha -> ymm14 (broadcast), beta -> ymm15 (broadcast)
    vbroadcastsd %xmm0, %ymm14
    vbroadcastsd %xmm1, %ymm15

#-------------------------------------------------------------------
# Step 1: C *= beta
#-------------------------------------------------------------------
    mov     %r10, %rax          # i counter = ni
    imul    %r11, %rax          # total elements = ni*nj
    mov     %r13, %rdi          # ptr into C
    xor     %rbx, %rbx          # index

.Lbeta_v4:
    mov     %rax, %rcx
    sub     %rbx, %rcx
    cmp     $4, %rcx
    jl      .Lbeta_tail
    vmulpd  (%rdi,%rbx,8), %ymm15, %ymm0
    vmovupd %ymm0, (%rdi,%rbx,8)
    add     $4, %rbx
    jmp     .Lbeta_v4

.Lbeta_tail:
    cmp     %rax, %rbx
    jge     .Lbeta_done
    vmulsd  (%rdi,%rbx,8), %xmm15, %xmm0
    vmovsd  %xmm0, (%rdi,%rbx,8)
    inc     %rbx
    jmp     .Lbeta_tail

.Lbeta_done:

#-------------------------------------------------------------------
# Step 2: C += alpha * A * B
# for i in 0..ni-1:
#   for k in 0..nk-1:
#     s = alpha * A[i*nk+k]
#     for j in 0..nj-1:
#       C[i*nj+j] += s * B[k*nj+j]
#-------------------------------------------------------------------
    xor     %rbx, %rbx          # i = 0

.Li_loop:
    cmp     %r10, %rbx
    jge     .Ldone

    # Crow = C + i*nj*8
    mov     %rbx, %rax
    imul    %r11, %rax
    lea     (%r13,%rax,8), %rcx     # rcx = Crow

    # Arow = A + i*nk*8
    mov     %rbx, %rax
    imul    %r12, %rax
    lea     (%r14,%rax,8), %rsi     # rsi = Arow

    mov     %r15, %rdi              # Brow = B (k=0)
    xor     %r8, %r8                # k = 0

.Lk_loop:
    cmp     %r12, %r8
    jge     .Lk_done

    # s = alpha * Arow[k]
    vmovsd  (%rsi,%r8,8), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm13

    # skip if zero? (not needed for correctness) -- just compute

    xor     %r9, %r9                # j = 0

    # unrolled by 16
    mov     %r11, %rdx
    and     $-16, %rdx              # rdx = nj rounded down to multiple of 16
    test    %rdx, %rdx
    jz      .Lj8

.Lj16:
    vmovupd (%rdi,%r9,8), %ymm0
    vmovupd 32(%rdi,%r9,8), %ymm1
    vmovupd 64(%rdi,%r9,8), %ymm2
    vmovupd 96(%rdi,%r9,8), %ymm3
    vmovupd (%rcx,%r9,8), %ymm4
    vmovupd 32(%rcx,%r9,8), %ymm5
    vmovupd 64(%rcx,%r9,8), %ymm6
    vmovupd 96(%rcx,%r9,8), %ymm7
    vfmadd231pd %ymm13, %ymm0, %ymm4
    vfmadd231pd %ymm13, %ymm1, %ymm5
    vfmadd231pd %ymm13, %ymm2, %ymm6
    vfmadd231pd %ymm13, %ymm3, %ymm7
    vmovupd %ymm4, (%rcx,%r9,8)
    vmovupd %ymm5, 32(%rcx,%r9,8)
    vmovupd %ymm6, 64(%rcx,%r9,8)
    vmovupd %ymm7, 96(%rcx,%r9,8)
    add     $16, %r9
    cmp     %rdx, %r9
    jl      .Lj16

.Lj8:
    mov     %r11, %rdx
    sub     %r9, %rdx
    cmp     $8, %rdx
    jl      .Lj4
    vmovupd (%rdi,%r9,8), %ymm0
    vmovupd 32(%rdi,%r9,8), %ymm1
    vmovupd (%rcx,%r9,8), %ymm4
    vmovupd 32(%rcx,%r9,8), %ymm5
    vfmadd231pd %ymm13, %ymm0, %ymm4
    vfmadd231pd %ymm13, %ymm1, %ymm5
    vmovupd %ymm4, (%rcx,%r9,8)
    vmovupd %ymm5, 32(%rcx,%r9,8)
    add     $8, %r9

.Lj4:
    mov     %r11, %rdx
    sub     %r9, %rdx
    cmp     $4, %rdx
    jl      .Lj1
    vmovupd (%rdi,%r9,8), %ymm0
    vmovupd (%rcx,%r9,8), %ymm4
    vfmadd231pd %ymm13, %ymm0, %ymm4
    vmovupd %ymm4, (%rcx,%r9,8)
    add     $4, %r9

.Lj1:
    cmp     %r11, %r9
    jge     .Lj_done
    vmovsd  (%rdi,%r9,8), %xmm0
    vmovsd  (%rcx,%r9,8), %xmm4
    vfmadd231sd %xmm13, %xmm0, %xmm4
    vmovsd  %xmm4, (%rcx,%r9,8)
    inc     %r9
    jmp     .Lj1

.Lj_done:
    # advance B row pointer by nj doubles
    lea     (%rdi,%r11,8), %rdi
    inc     %r8
    jmp     .Lk_loop

.Lk_done:
    inc     %rbx
    jmp     .Li_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
