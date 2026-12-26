# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# Arguments (SysV AMD64):
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   xmm0 = alpha
#   xmm1 = beta
#   rcx = C
#   r8  = A
#   r9  = B
#
# A[i][k] = A + i*nk + k   (row stride nk)
# B[k][j] = B + k*nj + j   (row stride nj)
# C[i][j] = C + i*nj + j   (row stride nj)

    .text
    .globl gemm
    .type gemm, @function

gemm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save alpha/beta broadcasts on stack (32 bytes each, 16-byte aligned region)
    sub     $64, %rsp
    vbroadcastsd %xmm0, %ymm2
    vbroadcastsd %xmm1, %ymm3
    vmovapd %ymm2, 0(%rsp)      # [rsp+0]  = alpha broadcast
    vmovapd %ymm3, 32(%rsp)     # [rsp+32] = beta broadcast

    # Save nj and nk (original argument regs get reused)
    mov     %rsi, %rbp          # rbp = nj (kept for whole function)
    mov     %rdx, %r12          # r12 = nk (kept for whole function)

    mov     %rdi, %rbx          # rbx = ni counter
    mov     %rcx, %r10          # r10 = Ci, current row pointer into C
    mov     %r8,  %r11          # r11 = Ai, current row pointer into A
    # %r9 already holds B base pointer; keep it as the B base (unchanged across rows)

    mov     %rbp, %r15
    shl     $3, %r15            # r15 = nj*8 (byte row-stride for C and B) -- recompute per use too

.row_loop:
    test    %rbx, %rbx
    jle     .done

    # ---- C[i][j] = beta * C[i][j] for j in [0, nj) ----
    vmovapd 32(%rsp), %ymm1      # beta broadcast
    mov     %rbp, %r13           # j counter = nj
    mov     %r10, %r14           # pointer into current C row

.scale_loop:
    cmp     $4, %r13
    jl      .scale_tail
    vmovupd (%r14), %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4
    vmovupd %ymm4, (%r14)
    add     $32, %r14
    sub     $4, %r13
    jmp     .scale_loop

.scale_tail:
    test    %r13, %r13
    jz      .scale_done
    vmovsd  (%r14), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14)
    add     $8, %r14
    dec     %r13
    jmp     .scale_tail

.scale_done:
    # ---- for k in [0, nk): C[i][j] += alpha * A[i][k] * B[k][j] ----
    mov     %r12, %r13           # k counter = nk
    mov     %r9,  %rcx           # Bk = B base (row 0)
    mov     %r11, %rdx           # pointer into Ai (A[i][k]); note: rdx/nk original value already saved in r12

.k_loop:
    test    %r13, %r13
    jle     .k_done

    vmovsd  (%rdx), %xmm5              # A[i][k]
    vmovapd 0(%rsp), %ymm0              # alpha broadcast
    vmulsd  %xmm0, %xmm5, %xmm5         # alpha * A[i][k]
    vbroadcastsd %xmm5, %ymm6           # ymm6 = broadcast(alpha*A[i][k])

    mov     %rbp, %rsi                 # j counter = nj (rsi free to reuse now)
    mov     %r10, %r14                 # Cij pointer
    mov     %rcx, %r8                  # Bkj pointer (r8 free to reuse now; A base no longer needed per-row, Ai tracked via r11/rdx)

.j_loop:
    cmp     $4, %rsi
    jl      .j_tail
    vmovupd (%r14), %ymm7
    vmovupd (%r8), %ymm8
    vmulpd  %ymm6, %ymm8, %ymm8
    vaddpd  %ymm7, %ymm8, %ymm7
    vmovupd %ymm7, (%r14)
    add     $32, %r14
    add     $32, %r8
    sub     $4, %rsi
    jmp     .j_loop

.j_tail:
    test    %rsi, %rsi
    jz      .j_done
    vmovsd  (%r14), %xmm7
    vmovsd  (%r8), %xmm8
    vmulsd  %xmm6, %xmm8, %xmm8
    vaddsd  %xmm7, %xmm8, %xmm7
    vmovsd  %xmm7, (%r14)
    add     $8, %r14
    add     $8, %r8
    dec     %rsi
    jmp     .j_tail

.j_done:
    add     $8, %rdx                   # advance A pointer to next k (A[i][k+1])

    mov     %rbp, %rax
    shl     $3, %rax
    add     %rax, %rcx                 # Bk += nj*8 (advance to next row of B)

    dec     %r13
    jmp     .k_loop

.k_done:
    # advance row pointers: Ci += nj*8, Ai += nk*8
    mov     %rbp, %rax
    shl     $3, %rax
    add     %rax, %r10                 # Ci += nj*8

    mov     %r12, %rax
    shl     $3, %rax
    add     %rax, %r11                 # Ai += nk*8

    dec     %rbx
    jmp     .row_loop

.done:
    add     $64, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size gemm, .-gemm
