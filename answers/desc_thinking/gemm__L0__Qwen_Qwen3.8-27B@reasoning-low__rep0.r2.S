.code64
.globl gemm
.type gemm, @function
gemm:
    push    rbp
    push    rbx
    push    r10
    push    r11
    push    r12
    push    r13
    push    r14
    push    r15
    sub     rsp, 32

    mov     r14, rdi          # r14 = ni
    mov     r15, rsi          # r15 = nj
    mov     r11, rdx          # r11 = nk
    mov     r12, rcx          # r12 = C
    mov     rbx, r8           # rbx = A
    mov     r13, r9           # r13 = B

    movsd   [rsp], xmm0       # [rsp] = alpha
    movsd   [rsp+8], xmm1     # [rsp+8] = beta

    xor     r10, r10          # i = 0

.Li_loop:
    cmp     r10, r14
    jae     .Ldone

    # rsi = &C[i * nj]
    mov     rax, r10
    imul    rax, r15
    lea     rsi, [r12 + rax*8]

    # Scale C[i,:] by beta
    mov     r8, r15
    shr     r8, 2
    xor     rdx, rdx
    vbroadcastsd ymm2, [rsp+8]

.Lscale_vec:
    test    r8, r8
    jz      .Lscale_tail
    vmovupd ymm3, [rsi + rdx]
    vmulpd  ymm3, ymm3, ymm2
    vmovupd [rsi + rdx], ymm3
    add     rdx, 32
    dec     r8
    jmp     .Lscale_vec

.Lscale_tail:
    mov     r8, r15
    and     r8, 3
    test    r8, r8
    jz      .Lscale_done
    movsd   xmm3, [rsp+8]
    mulsd   xmm3, [rsi + rdx]
    movsd   [rsi + rdx], xmm3
    cmp     r8, 1
    jbe     .Lscale_done
    mulsd   xmm3, [rsi + rdx+8]
    movsd   [rsi + rdx+8], xmm3
    cmp     r8, 2
    jbe     .Lscale_done
    mulsd   xmm3, [rsi + rdx+16]
    movsd   [rsi + rdx+16], xmm3
.Lscale_done:

    # k loop
    xor     rcx, rcx          # k = 0
.Lk_loop:
    cmp     rcx, r11
    jae     .Lk_done

    # scalar = alpha * A[i, k]
    mov     r8, r10
    imul    r8, r11
    add     r8, rcx
    movsd   xmm2, [rbx + r8*8]
    mulsd   xmm2, [rsp]
    movsd   [rsp+16], xmm2

    # rdi = &B[k * nj]
    mov     r8, rcx
    imul    r8, r15
    lea     rdi, [r13 + r8*8]

    # Inner loop: C[i,j] += scalar * B[k,j]
    xor     r9, r9
    mov     r8, r15
    shr     r8, 2
    vbroadcastsd ymm3, [rsp+16]

.Linner_vec:
    test    r8, r8
    jz      .Linner_tail
    vmovupd ymm4, [rsi + r9]
    vmovupd ymm5, [rdi + r9]
    vmulpd  ymm5, ymm5, ymm3
    vaddpd  ymm4, ymm4, ymm5
    vmovupd [rsi + r9], ymm4
    add     r9, 32
    dec     r8
    jmp     .Linner_vec

.Linner_tail:
    mov     r8, r15
    and     r8, 3
    test    r8, r8
    jz      .Linner_done
    movsd   xmm3, [rdi + r9]
    mulsd   xmm3, [rsp+16]
    addsd   [rsi + r9], xmm3
    cmp     r8, 1
    jbe     .Linner_done
    movsd   xmm3, [rdi + r9+8]
    mulsd   xmm3, [rsp+16]
    addsd   [rsi + r9+8], xmm3
    cmp     r8, 2
    jbe     .Linner_done
    movsd   xmm3, [rdi + r9+16]
    mulsd   xmm3, [rsp+16]
    addsd   [rsi + r9+16], xmm3
.Linner_done:

    inc     rcx
    jmp     .Lk_loop
.Lk_done:

    inc     r10
    jmp     .Li_loop

.Ldone:
    add     rsp, 32
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     r11
    pop     r10
    pop     rbx
    pop     rbp
    ret
    .size gemm, .-gemm
