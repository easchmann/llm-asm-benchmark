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
    # Prologue
    push    rbp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    push    r10
    push    r11
    sub     rsp, 48

    # Save arguments to local stack
    # After 8 pushes, original RSP is at [rsp + 64]
    # B is at original RSP+8 = [rsp + 64 + 8] = [rsp + 72]
    # C is at original RSP+16 = [rsp + 64 + 16] = [rsp + 80]
    # D is at original RSP+24 = [rsp + 64 + 24] = [rsp + 88]

    mov     [rsp+0],  rdi      # ni
    mov     [rsp+8],  rsi      # nj
    mov     [rsp+16], rdx      # nk
    mov     [rsp+24], rcx      # nl
    movsd   [rsp+32], xmm0     # alpha
    movsd   [rsp+40], xmm1     # beta
    mov     [rsp+48], r8       # tmp
    mov     [rsp+56], r9       # A
    mov     rax, [rsp+72]      # B
    mov     [rsp+64], rax
    mov     rax, [rsp+80]      # C
    mov     [rsp+72], rax
    mov     rax, [rsp+88]      # D
    mov     [rsp+80], rax

    # Set up rbp for local access
    lea     rbp, [rsp]

    # Local offsets (from rbp):
    # ni:    0
    # nj:    8
    # nk:   16
    # nl:   24
    # alpha:32
    # beta: 40
    # tmp:  48
    # A:    56
    # B:    64
    # C:    72
    # D:    80

    # =========================================================================
    # First computation: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # =========================================================================

    mov     r12, [rbp+0]       # ni
    test    r12, r12
    jle     .Lfirst_loop_done

    xor     r13, r13           # i = 0

.Lfirst_i:
    cmp     r13, [rbp+0]       # if i >= ni, done
    jge     .Lfirst_loop_done

    xor     r14, r14           # j = 0

.Lfirst_j:
    cmp     r14, [rbp+8]       # if j >= nj, next i
    jge     .Lfirst_i_next_i

    xor     r15, r15           # k = 0
    xorps   xmm5, xmm5         # sum = 0.0

.Lfirst_k:
    # Load A[i][k]: A + (i*nk + k) * 8
    mov     r10, r13
    imul    r10, [rbp+16]      # i * nk
    add     r10, r15           # + k
    shl     r10, 3             # * 8
    add     r10, [rbp+56]      # + A
    movsd   xmm6, [r10]

    # Load B[k][j]: B + (k*nj + j) * 8
    mov     r11, r15
    imul    r11, [rbp+8]       # k * nj
    add     r11, r14           # + j
    shl     r11, 3             # * 8
    add     r11, [rbp+64]      # + B
    movsd   xmm7, [r11]

    # sum += A[i][k] * B[k][j]
    mulsd   xmm6, xmm7
    addsd   xmm5, xmm6

    inc     r15
    cmp     r15, [rbp+16]
    jl      .Lfirst_k

    # tmp[i][j] = alpha * sum
    mulsd   xmm5, [rbp+32]

    # Store to tmp[i][j]: tmp + (i*nj + j) * 8
    mov     r10, r13
    imul    r10, [rbp+8]       # i * nj
    add     r10, r14           # + j
    shl     r10, 3             # * 8
    add     r10, [rbp+48]      # + tmp
    movsd   [r10], xmm5

    inc     r14
    jmp     .Lfirst_j

.Lfirst_i_next_i:
    inc     r13
    jmp     .Lfirst_i

.Lfirst_loop_done:
    # =========================================================================
    # Second computation: D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
    # =========================================================================

    mov     r12, [rbp+0]       # ni
    test    r12, r12
    jle     .Lsecond_loop_done

    xor     r13, r13           # i = 0

.Lsecond_i:
    cmp     r13, [rbp+0]       # if i >= ni, done
    jge     .Lsecond_loop_done

    xor     r14, r14           # j = 0

.Lsecond_j:
    cmp     r14, [rbp+24]      # if j >= nl, next i
    jge     .Lsecond_i_next_i

    xor     r15, r15           # k = 0
    xorps   xmm5, xmm5         # sum = 0.0

.Lsecond_k:
    # Load tmp[i][k]: tmp + (i*nj + k) * 8
    mov     r10, r13
    imul    r10, [rbp+8]       # i * nj
    add     r10, r15           # + k
    shl     r10, 3             # * 8
    add     r10, [rbp+48]      # + tmp
    movsd   xmm6, [r10]

    # Load C[k][j]: C + (k*nl + j) * 8
    mov     r11, r15
    imul    r11, [rbp+24]      # k * nl
    add     r11, r14           # + j
    shl     r11, 3             # * 8
    add     r11, [rbp+72]      # + C
    movsd   xmm7, [r11]

    # sum += tmp[i][k] * C[k][j]
    mulsd   xmm6, xmm7
    addsd   xmm5, xmm6

    inc     r15
    cmp     r15, [rbp+8]       # nj
    jl      .Lsecond_k

    # D[i][j] = beta * D[i][j] + sum
    mov     r10, r13
    imul    r10, [rbp+24]      # i * nl
    add     r10, r14           # + j
    shl     r10, 3             # * 8
    add     r10, [rbp+80]      # + D
    movsd   xmm6, [r10]
    mulsd   xmm6, [rbp+40]     # * beta
    addsd   xmm5, xmm6
    movsd   [r10], xmm5

    inc     r14
    jmp     .Lsecond_j

.Lsecond_i_next_i:
    inc     r13
    jmp     .Lsecond_i

.Lsecond_loop_done:
    # Epilogue
    add     rsp, 48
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
