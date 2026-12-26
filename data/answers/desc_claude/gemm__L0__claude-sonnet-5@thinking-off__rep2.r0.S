# gemm.S
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V AMD64 calling convention:
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   xmm0 = alpha
#   xmm1 = beta
#   rcx = C
#   r8  = A
#   r9  = B

    .text
    .globl gemm
    .type gemm,@function

gemm:
    # Save broadcasted alpha/beta into ymm/xmm regs we control across calls.
    # We'll keep alpha and beta broadcast vectors on stack-free registers.
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    # Save args into stable registers.
    movq    %rdi, %r10        # ni
    movq    %rsi, %r11        # nj
    movq    %rdx, %r12        # nk
    movq    %rcx, %r13        # C
    movq    %r8,  %r14        # A
    movq    %r9,  %r15        # B

    # Broadcast alpha (xmm0) and beta (xmm1) into ymm registers.
    vbroadcastsd %xmm0, %ymm2   # ymm2 = alpha broadcast (4 doubles)
    vbroadcastsd %xmm1, %ymm3   # ymm3 = beta broadcast

    movq    $0, %rbp           # i = 0

.i_loop:
    cmpq    %r10, %rbp
    jge     .done

    # rax = i * nj  (row offset into C, in elements)
    movq    %rbp, %rax
    imulq   %r11, %rax
    # rbx = pointer to C[i*nj]
    leaq    (%r13,%rax,8), %rbx

    # --- Step 1: C[i*nj + j] *= beta for j in [0, nj) ---
    movq    %r11, %rcx         # j counter remaining
    movq    %rbx, %r9          # pointer walker for this step

.beta_vec_loop:
    cmpq    $4, %rcx
    jl      .beta_scalar_loop
    vmovupd (%r9), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r9)
    addq    $32, %r9
    subq    $4, %rcx
    jmp     .beta_vec_loop

.beta_scalar_loop:
    cmpq    $0, %rcx
    jle     .beta_done
    movsd   (%r9), %xmm4
    mulsd   %xmm1, %xmm4
    movsd   %xmm4, (%r9)
    addq    $8, %r9
    decq    %rcx
    jmp     .beta_scalar_loop

.beta_done:

    # --- Step 2: for k in [0, nk): C[i*nj + j] += alpha * A[i*nk+k] * B[k*nj+j] ---
    # rax = i * nk (row offset into A)
    movq    %rbp, %rax
    imulq   %r12, %rax
    # r9 = pointer to A[i*nk]
    leaq    (%r14,%rax,8), %r9

    movq    $0, %rdx           # k = 0

.k_loop:
    cmpq    %r12, %rdx
    jge     .i_next

    # scalar a = A[i*nk + k]
    movsd   (%r9,%rdx,8), %xmm5
    # aval = alpha * a
    mulsd   %xmm0, %xmm5
    # broadcast aval into ymm5
    vbroadcastsd %xmm5, %ymm5

    # B row pointer: B + (k*nj)*8
    movq    %rdx, %rax
    imulq   %r11, %rax
    leaq    (%r15,%rax,8), %r8     # r8 = &B[k*nj]

    movq    %rbx, %rdi          # C row pointer walker
    movq    %r8, %rsi           # B row pointer walker
    movq    %r11, %rcx          # j counter remaining

.j_vec_loop:
    cmpq    $4, %rcx
    jl      .j_scalar_loop
    vmovupd (%rdi), %ymm6        # C chunk
    vmovupd (%rsi), %ymm7        # B chunk
    vmulpd  %ymm5, %ymm7, %ymm7  # aval * B
    vaddpd  %ymm6, %ymm7, %ymm6
    vmovupd %ymm6, (%rdi)
    addq    $32, %rdi
    addq    $32, %rsi
    subq    $4, %rcx
    jmp     .j_vec_loop

.j_scalar_loop:
    cmpq    $0, %rcx
    jle     .j_done
    movsd   (%rdi), %xmm6
    movsd   (%rsi), %xmm7
    mulsd   %xmm5, %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, (%rdi)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rcx
    jmp     .j_scalar_loop

.j_done:
    incq    %rdx
    jmp     .k_loop

.i_next:
    incq    %rbp
    jmp     .i_loop

.done:
    vzeroupper
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size gemm, .-gemm
