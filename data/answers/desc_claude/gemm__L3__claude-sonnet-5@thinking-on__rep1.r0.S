.globl gemm
.text
gemm:
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
    # rcx = C, r8 = A, r9 = B

    mov     %rdx, %r13          # r13 = nk (constant)

    vbroadcastsd %xmm0, %ymm0   # ymm0 = {alpha,alpha,alpha,alpha}; xmm0 low lane still == alpha
    vbroadcastsd %xmm1, %ymm1   # ymm1 = {beta,beta,beta,beta};  xmm1 low lane still == beta

.Louter:
    test    %rdi, %rdi
    jz      .Ldone
    dec     %rdi

    mov     %r13, %r14          # r14 = k counter = nk
    mov     %r9,  %r12          # r12 = current B row pointer, reset to B base

    lea     (%rcx,%rsi,8), %r15 # r15 = row_C_end = row_C + nj*8

    # ---- scale current row of C by beta ----
    mov     %rcx, %r10
.Lscale_vec:
    lea     32(%r10), %rax
    cmp     %r15, %rax
    ja      .Lscale_rem
    vmovupd (%r10), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r10)
    mov     %rax, %r10
    jmp     .Lscale_vec
.Lscale_rem:
    cmp     %r15, %r10
    jae     .Lscale_done
    movsd   (%r10), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, (%r10)
    add     $8, %r10
    jmp     .Lscale_rem
.Lscale_done:

    # ---- accumulate alpha * A[i,k] * B[k,:] into row of C, for all k ----
.Lk_loop:
    test    %r14, %r14
    jz      .Lk_done
    dec     %r14

    movsd   (%r8), %xmm2        # a = A[i,k]
    add     $8, %r8             # advance row_A pointer (sequential over k)
    mulsd   %xmm0, %xmm2        # a * alpha
    vbroadcastsd %xmm2, %ymm2   # broadcast a*alpha into all 4 lanes

    mov     %rcx, %r10          # local pointer into C row
    mov     %r12, %r11          # local pointer into B row

.Linner_vec:
    lea     32(%r10), %rax
    cmp     %r15, %rax
    ja      .Linner_rem
    vmovupd (%r11), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd (%r10), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r10)
    mov     %rax, %r10
    add     $32, %r11
    jmp     .Linner_vec
.Linner_rem:
    cmp     %r15, %r10
    jae     .Linner_done
    movsd   (%r11), %xmm3
    mulsd   %xmm2, %xmm3
    movsd   (%r10), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%r10)
    add     $8, %r10
    add     $8, %r11
    jmp     .Linner_rem
.Linner_done:
    mov     %r11, %r12          # save advanced B row pointer for next k

    jmp     .Lk_loop
.Lk_done:

    lea     (%rcx,%rsi,8), %rcx # advance row_C to next row (r8 already advanced by nk*8)

    jmp     .Louter

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    ret
