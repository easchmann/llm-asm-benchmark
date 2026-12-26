    .text
    .globl gemm
    .type gemm,@function
gemm:
    # void gemm(long ni, long nj, long nk, double alpha, double beta,
    #           double *C, const double *A, const double *B)
    # rdi=ni  rsi=nj  rdx=nk  xmm0=alpha  xmm1=beta  rcx=C  r8=A  r9=B

    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12        # r12 = ni
    mov %rsi, %r13        # r13 = nj
    mov %rdx, %r14        # r14 = nk
    mov %rcx, %rbx        # rbx = C (will become running row pointer)
    mov %r8,  %r15        # r15 = A (will become running row pointer)
    mov %r9,  %rbp        # rbp = B (base, constant)

    # ---------------------------------------------------------------
    # Step 1: C = beta * C  (C is ni*nj contiguous doubles, row-major)
    # ---------------------------------------------------------------
    mov %r12, %rax
    imul %r13, %rax        # rax = ni*nj
    mov %rbx, %rdi         # traversal pointer into C
    vbroadcastsd %xmm1, %ymm1
    mov %rax, %rcx

.Lscale4:
    cmp $4, %rcx
    jl  .Lscale_rem_test
    vmovupd (%rdi), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi)
    add $32, %rdi
    sub $4, %rcx
    jmp .Lscale4

.Lscale_rem_test:
    test %rcx, %rcx
    jz  .Lscale_done
.Lscale_rem:
    vmovsd (%rdi), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rdi)
    add $8, %rdi
    dec %rcx
    jnz .Lscale_rem
.Lscale_done:

    # ---------------------------------------------------------------
    # Step 2: C += alpha * A * B
    # ---------------------------------------------------------------
    vbroadcastsd %xmm0, %ymm0     # alpha broadcast (low lane stays = alpha)

    mov %r13, %r8
    shl $3, %r8                   # r8 = nj*8  (row stride of C/B in bytes)
    mov %r14, %rdx
    shl $3, %rdx                  # rdx = nk*8 (row stride of A in bytes)

.Louter:
    test %r12, %r12
    jz  .Louter_done

    mov %rbp, %r9          # r9 = Brow pointer, reset to start of B
    mov %r14, %r10         # r10 = k counter = nk
    mov %r15, %r11         # r11 = pointer to A[i][k], starts at row start

.Linner_k:
    test %r10, %r10
    jz  .Linner_k_done

    vmovsd (%r11), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3      # aalpha = alpha * A[i][k]
    vbroadcastsd %xmm3, %ymm3

    mov %rbx, %rdi          # Crow traversal pointer
    mov %r9,  %rsi          # Brow traversal pointer
    mov %r13, %rcx          # j counter = nj

.Linner_j4:
    cmp $4, %rcx
    jl  .Linner_j_rem_test
    vmovupd (%rdi), %ymm4
    vmovupd (%rsi), %ymm5
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm5, %ymm4
    vmovupd %ymm4, (%rdi)
    add $32, %rdi
    add $32, %rsi
    sub $4, %rcx
    jmp .Linner_j4

.Linner_j_rem_test:
    test %rcx, %rcx
    jz  .Linner_j_done
.Linner_j_rem:
    vmovsd (%rdi), %xmm4
    vmovsd (%rsi), %xmm5
    vmulsd %xmm3, %xmm5, %xmm5
    vaddsd %xmm4, %xmm5, %xmm4
    vmovsd %xmm4, (%rdi)
    add $8, %rdi
    add $8, %rsi
    dec %rcx
    jnz .Linner_j_rem
.Linner_j_done:

    add $8, %r11            # next element of A row
    add %r8, %r9            # next row of B
    dec %r10
    jmp .Linner_k

.Linner_k_done:
    add %r8,  %rbx          # next row of C
    add %rdx, %r15          # next row of A
    dec %r12
    jmp .Louter

.Louter_done:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size gemm, .-gemm
