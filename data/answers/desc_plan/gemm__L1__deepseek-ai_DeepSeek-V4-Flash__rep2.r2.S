    .text
    .globl gemm

# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
# System V ABI:
#   rdi = ni, rsi = nj, rdx = nk
#   xmm0 = alpha, xmm1 = beta
#   rcx = C, r8 = A, r9 = B

gemm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save loop counters and params
    mov     %rdi, %rbx          # i counter = ni
    mov     %rsi, %r15          # nj
    mov     %rdx, %r14          # nk

    # Compute strides in bytes
    imul    $8, %r15, %r10      # C_row_stride = nj*8
    imul    $8, %r14, %r11      # A_row_stride = nk*8

    # Broadcast alpha and beta to vectors
    vbroadcastsd %xmm0, %ymm8   # ymm8 = alpha (broadcast)
    vbroadcastsd %xmm1, %ymm9   # ymm9 = beta (broadcast)

    # Outer loop over i
    xor     %r12, %r12          # i = 0
.Li_loop:
    cmp     %rbx, %r12
    jge     .Ldone

    # Compute row pointer for C
    mov     %r12, %rax
    imul    %r10, %rax
    add     %rcx, %rax
    mov     %rax, %rbp          # rbp = C + i*nj*8

    # ---- Step 1: C[i][j] *= beta for all j ----
    # Vectorized 4-wide
    xor     %r13, %r13          # j = 0
    mov     %r15, %rcx
    and     $-4, %rcx           # nj_full = nj & ~3
.Lbeta_vec_loop:
    cmp     %rcx, %r13
    jge     .Lbeta_vec_done
    vmovupd (%rbp,%r13,8), %ymm0
    vmulpd  %ymm9, %ymm0, %ymm0
    vmovupd %ymm0, (%rbp,%r13,8)
    add     $4, %r13
    jmp     .Lbeta_vec_loop
.Lbeta_vec_done:

    # Scalar tail for beta (0-3 elements)
.Lbeta_tail_loop:
    cmp     %r15, %r13
    jge     .Lbeta_done
    movsd   (%rbp,%r13,8), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, (%rbp,%r13,8)
    inc     %r13
    jmp     .Lbeta_tail_loop
.Lbeta_done:

    # ---- Step 2: inner k loop ----
    # Compute A row start: A + i*nk*8 = r8 + i*%r11
    mov     %r12, %rax
    imul    %r11, %rax
    add     %r8, %rax
    mov     %rax, %rdi          # rdi = A + i*nk*8 (advance per k)

    # k loop
    xor     %r13, %r13          # k = 0
.Lk_loop:
    cmp     %r14, %r13
    jge     .Lk_done

    # Load A[i][k]
    movsd   (%rdi,%r13,8), %xmm0    # xmm0 = A[i][k]
    
    # Compute alpha * A[i][k] broadcast
    vbroadcastsd %xmm0, %ymm10      # ymm10 = alpha * A[i][k] broadcast
    vmulpd  %ymm8, %ymm10, %ymm10   # ymm10 = alpha * A[i][k] broadcast

    # Compute B row start: B + k*nj*8
    mov     %r13, %rax
    imul    %r15, %rax          # k*nj
    imul    $8, %rax, %rax
    add     %r9, %rax
    mov     %rax, %rsi          # rsi = B + k*nj*8

    # Inner j loop (vector 4-wide)
    xor     %rcx, %rcx          # j = 0
    mov     %r15, %rdx
    and     $-4, %rdx           # nj_full
.Lj_vec_loop:
    cmp     %rdx, %rcx
    jge     .Lj_vec_done
    vmovupd (%rsi,%rcx,8), %ymm0    # B[k][j..j+3]
    vmovupd (%rbp,%rcx,8), %ymm1    # C[i][j..j+3]
    vfmadd231pd %ymm10, %ymm0, %ymm1  # ymm1 = ymm1 + ymm10*ymm0
    vmovupd %ymm1, (%rbp,%rcx,8)
    add     $4, %rcx
    jmp     .Lj_vec_loop
.Lj_vec_done:

    # Scalar tail for j (0-3)
.Lj_tail_loop:
    cmp     %r15, %rcx
    jge     .Lj_done
    movsd   (%rsi,%rcx,8), %xmm0    # B[k][j]
    movsd   (%rbp,%rcx,8), %xmm1    # C[i][j]
    mulsd   %xmm0, %xmm2           # xmm2 = alpha*A[i][k]*B[k][j]
    addsd   %xmm2, %xmm1           # C += ...
    movsd   %xmm1, (%rbp,%rcx,8)
    # Reload alpha*A[i][k] into xmm2 for next iteration
    vmovddup %xmm10, %xmm2          # Get low 64 bits of ymm10 as scalar
    inc     %rcx
    jmp     .Lj_tail_loop
.Lj_done:

    inc     %r13
    jmp     .Lk_loop
.Lk_done:

    # Increment i
    inc     %r12
    jmp     .Li_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
