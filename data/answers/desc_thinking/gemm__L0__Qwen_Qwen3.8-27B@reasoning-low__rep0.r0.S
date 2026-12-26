    .globl gemm
    .type gemm, @function
gemm:
    mov     r10, [rsp+8]          ; r10 = B (7th arg)
    push    rbp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    push    r11
    sub     rsp, 32               ; 16-byte aligned; space for alpha/beta/a_alpha

    mov     r14, rdi              ; r14 = ni
    mov     r15, rsi              ; r15 = nj
    mov     r11, rdx              ; r11 = nk
    mov     r13, r9               ; r13 = A base
    mov     r12, r8               ; r12 = C base
    ; r10 = B base
    ; xmm0 = alpha, xmm1 = beta

    movsd   [rsp], xmm0           ; alpha at [rsp]
    movsd   [rsp+8], xmm1         ; beta at [rsp+8]
    ; [rsp+16] = a_alpha temporary

    xor     eax, eax              ; i = 0

.Li_loop:
    cmp     rax, r14
    jae     .Ldone

    ; rbp = C + i*nj
    mov     rbp, r15
    imul    rbp, rax
    add     rbp, r12

    ; rbx = A + i*nk
    mov     rbx, r11
    imul    rbx, rax
    add     rbx, r13

    ; --- Scale C[i*nj + j] by beta ---
    mov     rcx, r15
    shr     rcx, 2                ; rcx = nj >> 2 (vector iterations)
    xor     edx, edx              ; byte offset = 0
    vmovsd  ymm2, [rsp+8]        ; ymm2 = beta broadcast

.Lscale_vec:
    test    rcx, rcx
    jz      .Lscale_tail
    vmovupd ymm3, [rbp + rdx]
    vmulpd  ymm3, ymm3, ymm2
    vmovupd [rbp + rdx], ymm3
    add     rdx, 32
    dec     rcx
    jmp     .Lscale_vec

.Lscale_tail:
    mov     r9, r15
    and     r9, 3                 ; r9 = nj & 3 (tail count: 0-3)
    test    r9, r9
    jz      .Lscale_done
    mulsd   [rbp + rdx], xmm1
    cmp     r9, 1
    jbe     .Lscale_done
    mulsd   [rbp + rdx+8], xmm1
    cmp     r9, 2
    jbe     .Lscale_done
    mulsd   [rbp + rdx+16], xmm1
.Lscale_done:

    ; --- K loop ---
    xor     ecx, ecx              ; k = 0
.Lk_loop:
    cmp     rcx, r11
    jae     .Lk_done

    ; a_alpha = alpha * A[i, k]
    movsd   xmm2, [rbx + rcx*8]
    mulsd   xmm2, xmm0
    movsd   [rsp+16], xmm2       ; store a_alpha for broadcast

    ; r8 = B + k*nj
    mov     r8, r15
    imul    r8, rcx
    add     r8, r10

    ; --- Inner j loop: C[i*nj+j] += a_alpha * B[k*nj+j] ---
    xor     edx, edx              ; byte offset = 0
    mov     r9, r15
    shr     r9, 2                 ; r9 = nj >> 2 (vector iterations)
    vmovsd  ymm3, [rsp+16]       ; ymm3 = a_alpha broadcast

.Linner_vec:
    test    r9, r9
    jz      .Linner_tail
    vmovupd ymm4, [rbp + rdx]
    vmovupd ymm5, [r8 + rdx]
    vmulpd  ymm5, ymm5, ymm3
    vaddpd  ymm4, ymm4, ymm5
    vmovupd [rbp + rdx], ymm4
    add     rdx, 32
    dec     r9
    jmp     .Linner_vec

.Linner_tail:
    mov     r9, r15
    and     r9, 3                 ; r9 = nj & 3 (tail count: 0-3)
    test    r9, r9
    jz      .Linner_done
    movsd   xmm3, [r8 + rdx]
    mulsd   xmm3, xmm2
    addsd   [rbp + rdx], xmm3
    cmp     r9, 1
    jbe     .Linner_done
    movsd   xmm3, [r8 + rdx+8]
    mulsd   xmm3, xmm2
    addsd   [rbp + rdx+8], xmm3
    cmp     r9, 2
    jbe     .Linner_done
    movsd   xmm3, [r8 + rdx+16]
    mulsd   xmm3, xmm2
    addsd   [rbp + rdx+16], xmm3
.Linner_done:

    inc     rcx
    jmp     .Lk_loop
.Lk_done:

    inc     rax
    jmp     .Li_loop

.Ldone:
    add     rsp, 32
    pop     r11
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret
    .size gemm, .-gemm
