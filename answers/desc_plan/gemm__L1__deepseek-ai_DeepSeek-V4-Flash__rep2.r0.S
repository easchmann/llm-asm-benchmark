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

    # Save loop counters
    mov     %rdi, %rbx          # i = ni
    mov     %rsi, %r15          # nj
    mov     %rdx, %r14          # nk

    # Compute strides in bytes
    imul    $8, %r15, %r10      # C_row_stride = nj*8
    imul    $8, %r14, %r11      # A_row_stride = nk*8

    # Check if nj == 0 (not expected, but safe)
    test    %r15, %r15
    jz      .Ldone

    # Broadcast beta to vector
    vbroadcastsd %xmm1, %ymm8   # ymm8 = beta (broadcast)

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
    vmulpd  %ymm8, %ymm0, %ymm0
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
    # rbp = C row pointer, r8 = A base, r9 = B base
    # Compute A row start: A + i*nk*8 = r8 + i*nk*8 = r8 + i*%r11
    mov     %r12, %rax
    imul    %r11, %rax
    add     %r8, %rax
    mov     %rax, %rdi          # rdi = A + i*nk*8 (we'll advance per k)

    # k loop
    xor     %r14, %r14          # k = 0 (we'll reuse r14 as k, but we need nk saved; use stack)
    push    %r14                # save nk on stack
    mov     %rdx, %r14          # r14 = nk (original)
    # Now r14 = k counter, but we need nk later. Save nk on stack.
    mov     %r14, (%rsp)        # (actually we pushed, so stack top = nk)

    xor     %r13, %r13          # k = 0
.Lk_loop:
    mov     (%rsp), %rax        # rax = nk
    cmp     %rax, %r13
    jge     .Lk_done

    # Load A[i][k]
    mov     (%rdi,%r13,8), %xmm9   # xmm9 = A[i][k]
    # Compute alpha * A[i][k] broadcast
    vbroadcastsd %xmm9, %ymm9      # ymm9 = A[i][k] broadcast
    vmulpd  %ymm0, %ymm9, %ymm9    # ymm9 = alpha * A[i][k] (using ymm0 = alpha broadcast)
    # But alpha is in xmm0; we need it broadcast. We'll do this before loop.

    # Compute B row start: B + k*nj*8
    mov     %r13, %rax
    imul    %r15, %rax          # k*nj
    imul    $8, %rax, %rax
    add     %r9, %rax
    mov     %rax, %rsi          # rsi = B + k*nj*8 (advance per j)

    # Inner j loop (vector 4-wide)
    xor     %rcx, %rcx          # j = 0
    mov     %r15, %rdx
    and     $-4, %rdx           # nj_full
.Lj_vec_loop:
    cmp     %rdx, %rcx
    jge     .Lj_vec_done
    vmovupd (%rsi,%rcx,8), %ymm10    # B[k][j..j+3]
    vfmadd231pd %ymm9, %ymm10, %ymm0  # ymm0 = ymm0 + ymm9*ymm10 (ymm0 is C vector)
    # Actually we need to load C[j..j+3], add, store
    vmovupd (%rbp,%rcx,8), %ymm11
    vfmadd231pd %ymm9, %ymm10, %ymm11 # ymm11 = ymm11 + ymm9*ymm10
    vmovupd %ymm11, (%rbp,%rcx,8)
    add     $4, %rcx
    jmp     .Lj_vec_loop
.Lj_vec_done:

    # Scalar tail for j (0-3)
.Lj_tail_loop:
    cmp     %r15, %rcx
    jge     .Lj_done
    movsd   (%rsi,%rcx,8), %xmm10     # B[k][j]
    movsd   (%rbp,%rcx,8), %xmm11     # C[i][j]
    # alpha * A[i][k] is in xmm9 (scalar)
    mulsd   %xmm9, %xmm10
    addsd   %xmm10, %xmm11
    movsd   %xmm11, (%rbp,%rcx,8)
    inc     %rcx
    jmp     .Lj_tail_loop
.Lj_done:

    inc     %r13
    jmp     .Lk_loop
.Lk_done:

    # Need to restore alpha broadcast for next iteration? Not needed.

    # Restore r14 from stack (nk) - but we saved nk at top of stack
    mov     (%rsp), %r14
    add     $8, %rsp           # pop the saved nk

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
