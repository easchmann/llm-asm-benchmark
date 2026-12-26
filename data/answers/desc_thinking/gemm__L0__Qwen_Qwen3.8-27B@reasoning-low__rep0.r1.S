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

    mov     r14, rdi
    mov     r15, rsi
    mov     r11, rdx
    mov     r12, rcx
    mov     r13, r8
    mov     rbx, r9

    movsd   [rsp], xmm0
    movsd   [rsp+8], xmm1

    xor     r10, r10

.Li_loop:
    cmp     r10, r14
    jae     .Ldone

    mov     rax, r10
    imul    rax, r15
    sal     rax, 3
    lea     rsi, [r12 + rax]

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
    mulsd   [rsi + rdx], xmm1
    cmp     r8, 1
    jbe     .Lscale_done
    mulsd   [rsi + rdx+8], xmm1
    cmp     r8, 2
    jbe     .Lscale_done
    mulsd   [rsi + rdx+16], xmm1
.Lscale_done:

    xor     ecx, ecx
.Lk_loop:
    cmp     rcx, r11
    jae     .Lk_done

    mov     r8, r10
    imul    r8, r11
    add     r8, rcx
    movsd   xmm2, [r13 + r8*8]
    mulsd   xmm2, xmm0
    movsd   [rsp+16], xmm2

    mov     r8, rcx
    imul    r8, r15
    sal     r8, 3
    lea     rdi, [rbx + r8]

    xor     edx, edx
    mov     r8, r15
    shr     r8, 2
    vbroadcastsd ymm3, [rsp+16]

.Linner_vec:
    test    r8, r8
    jz      .Linner_tail
    vmovupd ymm4, [rsi + rdx]
    vmovupd ymm5, [rdi + rdx]
    vmulpd  ymm5, ymm5, ymm3
    vaddpd  ymm4, ymm4, ymm5
    vmovupd [rsi + rdx], ymm4
    add     rdx, 32
    dec     r8
    jmp     .Linner_vec

.Linner_tail:
    mov     r8, r15
    and     r8, 3
    test    r8, r8
    jz      .Linner_done
    movsd   xmm3, [rdi + rdx]
    mulsd   xmm3, xmm2
    addsd   [rsi + rdx], xmm3
    cmp     r8, 1
    jbe     .Linner_done
    movsd   xmm3, [rdi + rdx+8]
    mulsd   xmm3, xmm2
    addsd   [rsi + rdx+8], xmm3
    cmp     r8, 2
    jbe     .Linner_done
    movsd   xmm3, [rdi + rdx+16]
    mulsd   xmm3, xmm2
    addsd   [rsi + rdx+16], xmm3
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
