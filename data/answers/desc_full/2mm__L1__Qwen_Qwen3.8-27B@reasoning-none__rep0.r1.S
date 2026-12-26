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
    sub     rsp, 32
    mov     rbp, rsp

    # Save all arguments to local stack variables
    # [rbp-8]   = ni
    # [rbp-16]  = nj
    # [rbp-24]  = nk
    # [rbp-32]  = nl
    # [rbp-40]  = alpha
    # [rbp-48]  = beta
    # [rbp-56]  = tmp
    # [rbp-64]  = A
    # [rbp-72]  = B
    # [rbp-80]  = C
    # [rbp-88]  = D

    mov     [rbp-8],  rdi      # ni
    mov     [rbp-16], rsi      # nj
    mov     [rbp-24], rdx      # nk
    mov     [rbp-32], rcx      # nl
    movsd   [rbp-40], xmm0     # alpha
    movsd   [rbp-48], xmm1     # beta
    mov     [rbp-56], r8       # tmp
    mov     [rbp-64], r9       # A
    mov     [rbp-72], [rbp+8+8]    # B (first stack arg)
    mov     [rbp-80], [rbp+8+16]   # C (second stack arg)
    mov     [rbp-88], [rbp+8+24]   # D (third stack arg)

    # =========================================================================
    # First computation: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # =========================================================================

.Lfirst_loop_i:
    mov     r12, [rbp-8]        # ni
    test    r12, r12
    jle     .Lfirst_loop_done
    mov     r13, r12
    dec     r13
    mov     r14, [rbp-16]       # nj
    mov     r15, [rbp-24]       # nk
    mov     rax, [rbp-64]       # A pointer
    mov     rbx, [rbp-72]       # B pointer
    mov     rsi, [rbp-56]       # tmp pointer

.Lfirst_j:
    mov     rcx, r15            # k = 0
    xorps   xmm5, xmm5          # sum = 0.0

.Lfirst_k:
    # Load A[i][k]: A + (i*nk + k) * 8
    # i = r13, nk = r15, k = rcx
    mov     rdx, r13
    imul    rdx, r15
    add     rdx, rcx
    shl     rdx, 3
    add     rdx, rax
    movsd   xmm6, [rdx]

    # Load B[k][j]: B + (k*nj + j) * 8
    # j = r14, nj = [rbp-16]
    mov     r10, rcx
    imul    r10, [rbp-16]
    add     r10, r14
    shl     r10, 3
    add     r10, rbx
    movsd   xmm7, [r10]

    # sum += A[i][k] * B[k][j]
    mulsd   xmm6, xmm7
    addsd   xmm5, xmm6

    # k++
    inc     rcx
    cmp     rcx, r15
    jne     .Lfirst_k

    # tmp[i][j] = alpha * sum
    movsd   xmm7, [rbp-40]      # alpha
    mulsd   xmm5, xmm7

    # Store to tmp[i][j]: tmp + (i*nj + j) * 8
    mov     r10, r13
    imul    r10, [rbp-16]
    add     r10, r14
    shl     r10, 3
    add     r10, rsi
    movsd   [r10], xmm5

    # j++
    inc     r14
    cmp     r14, [rbp-16]
    jb      .Lfirst_j

    # i++
    dec     r13
    jge     .Lfirst_j

.Lfirst_loop_done:
    # =========================================================================
    # Second computation: D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
    # =========================================================================

.Lsecond_loop_i:
    mov     r12, [rbp-8]        # ni
    test    r12, r12
    jle     .Lsecond_loop_done
    mov     r13, r12
    dec     r13
    mov     r14, [rbp-32]       # nl
    mov     r15, [rbp-16]       # nj (this is the k dimension for this loop)
    mov     rax, [rbp-56]       # tmp pointer
    mov     rbx, [rbp-80]       # C pointer
    mov     rsi, [rbp-88]       # D pointer

.Lsecond_j:
    mov     rcx, r15            # k = 0 (k goes from 0 to nj-1)
    xorps   xmm5, xmm5          # sum = 0.0

.Lsecond_k:
    # Load tmp[i][k]: tmp + (i*nj + k) * 8
    mov     rdx, r13
    imul    rdx, [rbp-16]
    add     rdx, rcx
    shl     rdx, 3
    add     rdx, rax
    movsd   xmm6, [rdx]

    # Load C[k][j]: C + (k*nl + j) * 8
    mov     r10, rcx
    imul    r10, [rbp-32]
    add     r10, r14
    shl     r10, 3
    add     r10, rbx
    movsd   xmm7, [r10]

    # sum += tmp[i][k] * C[k][j]
    mulsd   xmm6, xmm7
    addsd   xmm5, xmm6

    # k++
    inc     rcx
    cmp     rcx, [rbp-16]
    jne     .Lsecond_k

    # D[i][j] = beta * D[i][j] + sum
    mov     r10, r13
    imul    r10, [rbp-32]
    add     r10, r14
    shl     r10, 3
    add     r10, rsi
    movsd   xmm7, [r10]
    mulsd   xmm7, [rbp-48]      # beta
    addsd   xmm5, xmm7
    movsd   [r10], xmm5

    # j++
    inc     r14
    cmp     r14, [rbp-32]
    jb      .Lsecond_j

    # i++
    dec     r13
    jge     .Lsecond_j

.Lsecond_loop_done:
    # Epilogue
    leave
    ret

    .size mm2, .-mm2
