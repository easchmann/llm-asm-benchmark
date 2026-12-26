.text
.globl gemm
.type gemm, @function

gemm:
    push rbp
    mov rbp, rsp
    push r12
    push r13
    push r14
    push r15
    push r10
    push r11
    sub rsp, 16

    movsd [rsp], xmm0          ; save alpha
    movsd [rsp+8], xmm1        ; save beta

    mov r12, rdi               ; ni
    mov r13, rsi               ; nj
    mov r14, rdx               ; nk
    mov r15, rcx               ; C
    mov r10, r8                ; A
    mov r11, r9                ; B

    vbroadcastsd ymm3, [rsp]  ; ymm3 = alpha (broadcast, constant)

    dec r12
    jz .Ldone

.Li_loop:
    lea rax, [r10 + r12*r14*8]    ; A[i]
    lea rbx, [r15 + r12*r13*8]    ; C[i]

    ; === Vectorized: groups of 4 columns ===
    mov rcx, r13
    shr rcx, 2
    jz .Lscalar_start

    xor rdx, rdx             ; j-group index = 0

.Lvec_j:
    vmovupd ymm0, [rbx + rdx*32]   ; load C[i][j*4..j*4+3]
    vbroadcastsd ymm1, [rsp+8]     ; broadcast beta
    vmulpd ymm0, ymm0, ymm1        ; acc = beta * C[i][j*4..j*4+3]

    mov rsi, 0               ; k = 0
    lea rdi, [r11 + rdx*32]  ; B[0][j*4..j*4+3]

.Lk_vec:
    vbroadcastsd ymm1, [rax]       ; broadcast A[i][k]
    vmulpd ymm1, ymm1, ymm3        ; ymm1 = alpha * A[i][k]
    vmovupd ymm2, [rdi]            ; B[k][j*4..j*4+3]
    vmulpd ymm2, ymm2, ymm1        ; ymm2 = (alpha*A[i][k]) * B[k][j*4..j*4+3]
    vaddpd ymm0, ymm0, ymm2        ; acc += ymm2

    add rax, 8
    lea rdi, [rdi + r13*8]
    inc rsi
    cmp rsi, r14
    jl .Lk_vec

    vmovupd [rbx + rdx*32], ymm0   ; store C[i][j*4..j*4+3]

    inc rdx
    cmp rdx, rcx
    jl .Lvec_j

    jmp .Li_next

.Lscalar_start:
    mov rdx, r13
    and rdx, 3               ; rdx = nj % 4 (number of remaining scalar columns)
    jz .Li_next

    lea rax, [r10 + r12*r14*8]    ; A[i] (reset)
    mov rsi, r13
    sub rsi, rdx             ; rsi = first scalar column index
    movsd xmm2, [rsp]        ; alpha in register

.Lscalar_col:
    vmovsd ymm0, [rbx + rsi*8]    ; C[i][rsi]
    vmulsd ymm0, ymm0, [rsp+8]   ; * beta

    mov r8, 0                ; k = 0
    lea rdi, [r11 + rsi*8]   ; B[0][rsi]

.Lscalar_k:
    movsd xmm1, [rax]
    vmulsd xmm1, xmm1, xmm2       ; * alpha
    vmulsd xmm1, xmm1, [rdi]      ; * B[k][rsi]
    vaddsd ymm0, ymm0, xmm1       ; acc +=

    add rax, 8
    lea rdi, [rdi + r13*8]
    inc r8
    cmp r8, r14
    jl .Lscalar_k

    vmovsd [rbx + rsi*8], ymm0    ; store C[i][rsi]
    inc rsi
    dec rdx
    jnz .Lscalar_col

.Li_next:
    dec r12
    jnz .Li_loop

.Ldone:
    vzeroupper
    add rsp, 16
    pop r11
    pop r10
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    ret

.size gemm, .-gemm
