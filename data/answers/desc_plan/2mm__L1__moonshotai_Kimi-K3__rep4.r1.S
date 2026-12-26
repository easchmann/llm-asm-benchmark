# mm2: void mm2(long ni, long nj, long nk, long nl,
#               double alpha, double beta,
#               double *tmp, const double *A, const double *B,
#               const double *C, double *D)
#
# System V argument mapping at entry:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   r8 = tmp, r9 = A
#   xmm0 = alpha, xmm1 = beta
#   [rsp+8] = B, [rsp+16] = C, [rsp+24] = D   (rsp points at return address)
#
# Strategy (row-wise broadcast/accumulate, matrices row-major, j-contiguous):
#   Kernel 1 per row i: zero tmp[i][*], then for each k broadcast alpha*A[i][k]
#                       and run tmp[i][j] += factor * B[k][j] over j blocks.
#   Kernel 2 per row i: scale D[i][*] *= beta, then for each k broadcast
#                       tmp[i][k] and run D[i][j] += factor * C[k][j] over j.
# Each column sweep = 32-byte AVX loop + optional 16-byte step + 8-byte
# scalar loop; all bounds are byte counts derived from the runtime sizes
# (top-tested, signed comparisons, so every size >= 1 works).

    .text
    .globl  mm2
    .type   mm2, @function
mm2:
    # Fetch stack arguments BEFORE pushing anything.
    movq    8(%rsp), %r10           # r10 = B
    movq    16(%rsp), %r11          # r11 = C
    movq    24(%rsp), %rax          # rax = D

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rcx                    # [rsp+16] = nl (saved for kernel 2)
    pushq   %r11                    # [rsp+8]  = C  (saved for kernel 2)
    pushq   %rax                    # [rsp]    = D  (saved for kernel 2)

# ======================= Kernel 1: tmp = alpha * A * B =======================
    leaq    (,%rsi,8), %rcx         # rcx = nj*8       (tmp/B row size in bytes)
    leaq    -32(%rcx), %r11         # r11 = nj*8 - 32  (full-vector bound)
    vxorpd  %ymm3, %ymm3, %ymm3     # ymm3 = 0.0 constant

    xorq    %rbx, %rbx              # rbx = i = 0
    movq    %r8, %rbp               # rbp = &tmp[i][0]
    movq    %r9, %r12               # r12 = &A[i][0]
.Lk1_i:
    cmpq    %rdi, %rbx
    jge     .Lk1_done

    # ---- zero tmp[i][0..nj-1] ----
    xorq    %r15, %r15              # r15 = joff = 0
.Lk1_zero_vec:
    cmpq    %r11, %r15              # while joff <= nj*8-32
    jg      .Lk1_zero_16
    vmovupd %ymm3, (%rbp,%r15)
    addq    $32, %r15
    jmp     .Lk1_zero_vec
.Lk1_zero_16:
    leaq    16(%r15), %rax          # if joff+16 <= nj*8
    cmpq    %rcx, %rax
    jg      .Lk1_zero_scalar
    vmovupd %xmm3, (%rbp,%r15)
    addq    $16, %r15
.Lk1_zero_scalar:
    cmpq    %rcx, %r15              # while joff < nj*8
    jge     .Lk1_zero_done
    vmovsd  %xmm3, (%rbp,%r15)
    addq    $8, %r15
    jmp     .Lk1_zero_scalar
.Lk1_zero_done:

    # ---- for k: tmp[i][:] += (alpha*A[i][k]) * B[k][:] ----
    xorq    %r13, %r13              # r13 = k = 0
    movq    %r10, %r14              # r14 = &B[k][0] = B
.Lk1_k:
    cmpq    %rdx, %r13              # k < nk ?
    jge     .Lk1_next_i
    vmovsd  (%r12,%r13,8), %xmm4    # A[i][k]
    vmulsd  %xmm0, %xmm4, %xmm4     # factor = alpha*A[i][k]
    vbroadcastsd %xmm4, %ymm4       # ymm4 = [f,f,f,f], xmm4 = [f,f]
    xorq    %r15, %r15
.Lk1_acc_vec:
    cmpq    %r11, %r15
    jg      .Lk1_acc_16
    vmovupd (%rbp,%r15), %ymm7      # tmp[i][j..j+3]
    vmovupd (%r14,%r15), %ymm6      # B[k][j..j+3]
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%rbp,%r15)
    addq    $32, %r15
    jmp     .Lk1_acc_vec
.Lk1_acc_16:
    leaq    16(%r15), %rax
    cmpq    %rcx, %rax
    jg      .Lk1_acc_scalar
    vmovupd (%rbp,%r15), %xmm7
    vmovupd (%r14,%r15), %xmm6
    vmulpd  %xmm4, %xmm6, %xmm6
    vaddpd  %xmm6, %xmm7, %xmm7
    vmovupd %xmm7, (%rbp,%r15)
    addq    $16, %r15
.Lk1_acc_scalar:
    cmpq    %rcx, %r15
    jge     .Lk1_acc_done
    vmovsd  (%rbp,%r15), %xmm7
    vmovsd  (%r14,%r15), %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, (%rbp,%r15)
    addq    $8, %r15
    jmp     .Lk1_acc_scalar
.Lk1_acc_done:
    leaq    (%r14,%rsi,8), %r14     # B row += nj
    incq    %r13
    jmp     .Lk1_k
.Lk1_next_i:
    leaq    (%rbp,%rsi,8), %rbp     # tmp row += nj
    leaq    (%r12,%rdx,8), %r12     # A row += nk
    incq    %rbx
    jmp     .Lk1_i
.Lk1_done:

# ================= Kernel 2: D = beta*D + tmp * C =================
    movq    (%rsp), %rax            # rax = D
    movq    8(%rsp), %r11           # r11 = C
    movq    16(%rsp), %rcx          # rcx = nl
    leaq    (,%rcx,8), %r10         # r10 = nl*8       (D/C row size in bytes)
    leaq    -32(%r10), %rdx         # rdx = nl*8 - 32  (full-vector bound)
    vbroadcastsd %xmm1, %ymm2       # ymm2 = [beta,beta,beta,beta]

    xorq    %rbx, %rbx              # rbx = i = 0
    movq    %rax, %rbp              # rbp = &D[i][0]
    movq    %r8, %r12               # r12 = &tmp[i][0]
.Lk2_i:
    cmpq    %rdi, %rbx
    jge     .Lk2_done

    # ---- D[i][0..nl-1] *= beta ----
    xorq    %r15, %r15
.Lk2_scale_vec:
    cmpq    %rdx, %r15
    jg      .Lk2_scale_16
    vmovupd (%rbp,%r15), %ymm6
    vmulpd  %ymm2, %ymm6, %ymm6
    vmovupd %ymm6, (%rbp,%r15)
    addq    $32, %r15
    jmp     .Lk2_scale_vec
.Lk2_scale_16:
    leaq    16(%r15), %r9
    cmpq    %r10, %r9
    jg      .Lk2_scale_scalar
    vmovupd (%rbp,%r15), %xmm6
    vmulpd  %xmm2, %xmm6, %xmm6
    vmovupd %xmm6, (%rbp,%r15)
    addq    $16, %r15
.Lk2_scale_scalar:
    cmpq    %r10, %r15
    jge     .Lk2_scale_done
    vmovsd  (%rbp,%r15), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vmovsd  %xmm6, (%rbp,%r15)
    addq    $8, %r15
    jmp     .Lk2_scale_scalar
.Lk2_scale_done:

    # ---- for k (= 0..nj-1): D[i][:] += tmp[i][k] * C[k][:] ----
    xorq    %r13, %r13              # r13 = k = 0
    movq    %r11, %r14              # r14 = &C[k][0] = C
.Lk2_k:
    cmpq    %rsi, %r13              # k < nj ?
    jge     .Lk2_next_i
    vmovsd  (%r12,%r13,8), %xmm5    # tmp[i][k]
    vbroadcastsd %xmm5, %ymm5       # ymm5 = [t,t,t,t], xmm5 = [t,t]
    xorq    %r15, %r15
.Lk2_acc_vec:
    cmpq    %rdx, %r15
    jg      .Lk2_acc_16
    vmovupd (%rbp,%r15), %ymm7      # D[i][j..j+3]
    vmovupd (%r14,%r15), %ymm6      # C[k][j..j+3]
    vmulpd  %ymm5, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%rbp,%r15)
    addq    $32, %r15
    jmp     .Lk2_acc_vec
.Lk2_acc_16:
    leaq    16(%r15), %r9
    cmpq    %r10, %r9
    jg      .Lk2_acc_scalar
    vmovupd (%rbp,%r15), %xmm7
    vmovupd (%r14,%r15), %xmm6
    vmulpd  %xmm5, %xmm6, %xmm6
    vaddpd  %xmm6, %xmm7, %xmm7
    vmovupd %xmm7, (%rbp,%r15)
    addq    $16, %r15
.Lk2_acc_scalar:
    cmpq    %r10, %r15
    jge     .Lk2_acc_done
    vmovsd  (%rbp,%r15), %xmm7
    vmovsd  (%r14,%r15), %xmm6
    vmulsd  %xmm5, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, (%rbp,%r15)
    addq    $8, %r15
    jmp     .Lk2_acc_scalar
.Lk2_acc_done:
    leaq    (%r14,%rcx,8), %r14     # C row += nl
    incq    %r13
    jmp     .Lk2_k
.Lk2_next_i:
    leaq    (%rbp,%rcx,8), %rbp     # D row += nl
    leaq    (%r12,%rsi,8), %r12     # tmp row += nj
    incq    %rbx
    jmp     .Lk2_i
.Lk2_done:

# ======================= Epilogue =======================
    vzeroupper
    addq    $24, %rsp               # drop D / C / nl saved-value slots
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
