# x86-64 Linux, System V ABI
# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# Calling convention (11 arguments):
#   RDI  = ni
#   RSI  = nj
#   RDX  = nk
#   RCX  = nl
#   XMM0 = alpha
#   XMM1 = beta
#   R8   = tmp
#   R9   = A
#   [RSP+8]  = B
#   [RSP+16] = C
#   [RSP+24] = D

    .globl mm2
    .type mm2, @function

mm2:
    # Prologue: save callee-saved registers and set up stack
    push    rbp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    push    r10
    push    r11

    # RSP is now RSP_entry - 64
    # B is at [RSP + 8], C at [RSP + 16], D at [RSP + 24]
    # relative to the original RSP_entry.
    # Since we pushed 8 registers, RSP_entry = RSP + 64
    # B = [RSP + 64 + 8] = [RSP + 72]
    # C = [RSP + 64 + 16] = [RSP + 80]
    # D = [RSP + 64 + 24] = [RSP + 88]

    # Allocate local space: 96 bytes
    sub     rsp, 96
    mov     rbp, rsp

    # Save scalar arguments to local frame
    mov     [rbp+0],  rdi      # ni
    mov     [rbp+8],  rsi      # nj
    mov     [rbp+16], rdx      # nk
    mov     [rbp+24], rcx      # nl

    movsd   [rbp+32], xmm0     # alpha
    movsd   [rbp+40], xmm1     # beta

    mov     [rbp+48], r8       # tmp
    mov     [rbp+56], r9       # A

    # Load B, C, D from original stack positions
    mov     [rbp+64], [rbp+96+72]  # B: RSP_entry+8
    mov     [rbp+72], [rbp+96+80]  # C: RSP_entry+16
    mov     [rbp+80], [rbp+96+88]  # D: RSP_entry+24

    # =========================================================================
    # First computation: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # =========================================================================

    mov     rax, [rbp+0]       # ni
    test    rax, rax
    jle     .Lfirst_loop_done

    xor     rbx, rbx           # i = 0

.Lfirst_i:
    cmp     rbx, [rbp+0]       # if i >= ni, done
    jge     .Lfirst_loop_done

    xor     r12, r12           # j = 0

.Lfirst_j:
    cmp     r12, [rbp+8]       # if j >= nj, next i
    jge     .Lfirst_i_next_i

    xor     r13, r13           # k = 0
    xorps   xmm5, xmm5         # sum = 0.0

    # Pre-compute pointers
    # Row i of A: A + i * nk * 8
    mov     r10, rbx
    imul    r10, [rbp+16]      # i * nk
    imul    r10, r10, 8        # * 8
    add     r10, [rbp+56]      # + A
    mov     r14, r10           # ptr_A_row

    # Col j of B: B + j * 8
    mov     r11, r12
    imul    r11, r11, 8        # j * 8
    add     r11, [rbp+64]      # + B
    mov     r15, r11           # ptr_B_col_start

.Lfirst_k:
    # Load A[i][k]: ptr_A_row + k * 8
    mov     rax, r13
    imul    rax, rax, 8
    add     rax, r14
    movsd   xmm6, [rax]

    # Load B[k][j]: ptr_B_col_start + k * nj * 8
    mov     rax, r13
    imul    rax, [rbp+8]       # k * nj
    imul    rax, rax, 8        # * 8
    add     rax, r15
    movsd   xmm7, [rax]

    # sum += A[i][k] * B[k][j]
    mulsd   xmm6, xmm7
    addsd   xmm5, xmm6

    inc     r13
    cmp     r13, [rbp+16]
    jl      .Lfirst_k

    # tmp[i][j] = alpha * sum
    mulsd   xmm5, [rbp+32]

    # Store to tmp[i][j]: tmp + (i*nj + j) * 8
    mov     rax, rbx
    imul    rax, [rbp+8]       # i * nj
    add     rax, r12           # + j
    imul    rax, rax, 8        # * 8
    add     rax, [rbp+48]      # + tmp
    movsd   [rax], xmm5

    inc     r12
    jmp     .Lfirst_j

.Lfirst_i_next_i:
    inc     rbx
    jmp     .Lfirst_i

.Lfirst_loop_done:
    # =========================================================================
    # Second computation: D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
    # =========================================================================

    mov     rax, [rbp+0]       # ni
    test    rax, rax
    jle     .Lsecond_loop_done

    xor     rbx, rbx           # i = 0

.Lsecond_i:
    cmp     rbx, [rbp+0]       # if i >= ni, done
    jge     .Lsecond_loop_done

    xor     r12, r12           # j = 0

.Lsecond_j:
    cmp     r12, [rbp+24]      # if j >= nl, next i
    jge     .Lsecond_i_next_i

    xor     r13, r13           # k = 0
    xorps   xmm5, xmm5         # sum = 0.0

    # Pre-compute pointers
    # Row i of tmp: tmp + i * nj * 8
    mov     r10, rbx
    imul    r10, [rbp+8]       # i * nj
    imul    r10, r10, 8        # * 8
    add     r10, [rbp+48]      # + tmp
    mov     r14, r10           # ptr_tmp_row

    # Col j of C: C + j * 8
    mov     r11, r12
    imul    r11, r11, 8        # j * 8
    add     r11, [rbp+72]      # + C
    mov     r15, r11           # ptr_C_col_start

.Lsecond_k:
    # Load tmp[i][k]: ptr_tmp_row + k * 8
    mov     rax, r13
    imul    rax, rax, 8
    add     rax, r14
    movsd   xmm6, [rax]

    # Load C[k][j]: ptr_C_col_start + k * nl * 8
    mov     rax, r13
    imul    rax, [rbp+24]      # k * nl
    imul    rax, rax, 8        # * 8
    add     rax, r15
    movsd   xmm7, [rax]

    # sum += tmp[i][k] * C[k][j]
    mulsd   xmm6, xmm7
    addsd   xmm5, xmm6

    inc     r13
    cmp     r13, [rbp+8]       # nj
    jl      .Lsecond_k

    # D[i][j] = beta * D[i][j] + sum
    # Load D[i][j]
    mov     rax, rbx
    imul    rax, [rbp+24]      # i * nl
    add     rax, r12           # + j
    imul    rax, rax, 8        # * 8
    add     rax, [rbp+80]      # + D

    movsd   xmm6, [rax]
    mulsd   xmm6, [rbp+40]     # * beta
    addsd   xmm5, xmm6

    movsd   [rax], xmm5

    inc     r12
    jmp     .Lsecond_j

.Lsecond_i_next_i:
    inc     rbx
    jmp     .Lsecond_i

.Lsecond_loop_done:
    # Epilogue
    add     rsp, 96
    pop     r11
    pop     r10
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret

    .size mm2, .-mm2
