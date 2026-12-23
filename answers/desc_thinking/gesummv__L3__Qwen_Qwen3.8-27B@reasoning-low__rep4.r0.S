.text
.globl gesummv
.type gesummv, @function
.size gesummv, .-gesummv

gesummv:
    push    rbp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    sub     rsp, 8              ; 16-byte stack alignment

    mov     r12, rdi            ; r12 = n
    mov     r13, rsi            ; r13 = A
    mov     r14, rdx            ; r14 = B
    mov     rbx, rcx            ; rbx = tmp
    mov     r15, r8             ; r15 = x
    mov     rbp, r9             ; rbp = y
                                ; xmm0 = alpha, xmm1 = beta

    ; ===== Pass 1: tmp[i] = alpha * dot(A[i], x) =====
    xor     rax, rax
L1o:
    cmp     rax, r12
    je      L1f
    mov     rcx, rax
    imul    rcx, r12            ; rcx = i * n
    lea     rcx, [r13 + rcx*8]  ; rcx = &A[i][0]
    mov     rdx, r15            ; rdx = x
    xor     rsi, rsi            ; j = 0
    vxorps  ymm3, ymm3, ymm3   ; accumulator = 0

L1i:
    cmp     rsi, r12
    jge     L1h
    mov     r8, r12
    sub     r8, rsi
    cmp     r8, 4
    jl      L1t
    vmovupd ymm4, [rcx + rsi*8]
    vmovupd ymm5, [rdx + rsi*8]
    vmulpd  ymm4, ymm4, ymm5
    vaddpd  ymm3, ymm3, ymm4
    add     rsi, 4
    jmp     L1i

L1t:
    test    r8, r8
    jz      L1h
    vmovsd  xmm4, [rcx + rsi*8]
    vmulsd  xmm4, xmm4, [rdx + rsi*8]
    vaddsd  xmm3, xmm3, xmm4
    inc     rsi
    dec     r8
    test    r8, r8
    jz      L1h
    vmovsd  xmm4, [rcx + rsi*8]
    vmulsd  xmm4, xmm4, [rdx + rsi*8]
    vaddsd  xmm3, xmm3, xmm4
    inc     rsi
    dec     r8
    test    r8, r8
    jz      L1h
    vmovsd  xmm4, [rcx + rsi*8]
    vmulsd  xmm4, xmm4, [rdx + rsi*8]
    vaddsd  xmm3, xmm3, xmm4
    inc     rsi

L1h:
    ; Horizontal sum of ymm3 (4 doubles -> 1 double)
    vextractf128 xmm4, ymm3, 1
    vextractf128 xmm5, ymm3, 0
    vaddpd   xmm4, xmm4, xmm5
    vpshufd  xmm5, xmm4, 0x76
    vaddsd   xmm4, xmm4, xmm5
    vzeroupper
    vmulsd   xmm4, xmm4, xmm0   ; * alpha
    vmovsd   [rbx + rax*8], xmm4
    inc     rax
    jmp     L1o
L1f:

    ; ===== Pass 2: y[i] = tmp[i] + beta * dot(B[i], x) =====
    xor     rax, rax
L2o:
    cmp     rax, r12
    je      L2f
    mov     rcx, rax
    imul    rcx, r12
    lea     rcx, [r14 + rcx*8]
    mov     rdx, r15
    xor     rsi, rsi
    vxorps  ymm3, ymm3, ymm3

L2i:
    cmp     rsi, r12
    jge     L2h
    mov     r8, r12
    sub     r8, rsi
    cmp     r8, 4
    jl      L2t
    vmovupd ymm4, [rcx + rsi*8]
    vmovupd ymm5, [rdx + rsi*8]
    vmulpd  ymm4, ymm4, ymm5
    vaddpd  ymm3, ymm3, ymm4
    add     rsi, 4
    jmp     L2i

L2t:
    test    r8, r8
    jz      L2h
    vmovsd  xmm4, [rcx + rsi*8]
    vmulsd  xmm4, xmm4, [rdx + rsi*8]
    vaddsd  xmm3, xmm3, xmm4
    inc     rsi
    dec     r8
    test    r8, r8
    jz      L2h
    vmovsd  xmm4, [rcx + rsi*8]
    vmulsd  xmm4, xmm4, [rdx + rsi*8]
    vaddsd  xmm3, xmm3, xmm4
    inc     rsi
    dec     r8
    test    r8, r8
    jz      L2h
    vmovsd  xmm4, [rcx + rsi*8]
    vmulsd  xmm4, xmm4, [rdx + rsi*8]
    vaddsd  xmm3, xmm3, xmm4
    inc     rsi

L2h:
    vextractf128 xmm4, ymm3, 1
    vextractf128 xmm5, ymm3, 0
    vaddpd   xmm4, xmm4, xmm5
    vpshufd  xmm5, xmm4, 0x76
    vaddsd   xmm4, xmm4, xmm5
    vzeroupper
    vmulsd   xmm4, xmm4, xmm1       ; * beta
    vmovsd   xmm5, [rbx + rax*8]   ; load tmp[i]
    vaddsd   xmm4, xmm5, xmm4       ; tmp[i] + beta*dot
    vmovsd   [rbp + rax*8], xmm4   ; store y[i]
    inc     rax
    jmp     L2o
L2f:
    vzeroupper
    add     rsp, 8
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret

.section .note.GNU-stack,"",@progbits
