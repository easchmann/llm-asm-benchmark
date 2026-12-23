    .globl mm3
    .type mm3, @function
    .size mm3, .-mm3

mm3:
    push rbp
    mov rbp, rsp
    sub rsp, 112
    push rbx
    push r12
    push r13
    push r14
    push r15

    ; Save parameters to local variables
    mov [rbp-8],  rdi        ; ni
    mov [rbp-16], rsi        ; nj
    mov [rbp-24], rdx        ; nk
    mov [rbp-32], rcx        ; nl
    mov [rbp-40], r8         ; nm
    mov [rbp-48], r9         ; E
    mov [rbp-56], [rbp+16]   ; A
    mov [rbp-64], [rbp+24]   ; B
    mov [rbp-72], [rbp+32]   ; F
    mov [rbp-80], [rbp+40]   ; C
    mov [rbp-88], [rbp+48]   ; D
    mov [rbp-96], [rbp+56]   ; G

    ; ============================================================
    ; Phase 1: E[i][j] = sum_{k} A[i][k] * B[k][j]
    ; A: ni x nk, B: nk x nj, E: ni x nj
    ; ============================================================
    xor rbx, rbx
.p1_i:
    mov rax, [rbp-8]
    cmp rbx, rax
    jge .p1_done

    ; r14 = &A[i][0]
    mov r14, [rbp-56]
    mov rax, [rbp-24]
    imul rax, rbx
    lea r14, [r14 + rax*8]

    ; r15 = B base
    mov r15, [rbp-64]

    ; rdi = &E[i][0]
    mov rdi, [rbp-48]
    mov rax, [rbp-16]
    imul rax, rbx
    lea rdi, [rdi + rax*8]

    xor rsi, rsi
.p1_j:
    mov rax, [rbp-16]
    cmp rsi, rax
    jge .p1_ni

    ; Vectorized body if 4 columns remain
    mov rax, [rbp-16]
    sub rax, rsi
    cmp rax, 4
    jl .p1_js

    vpxor ymm0, ymm0, ymm0
    xor r8, r8
.p1_k:
    mov rax, [rbp-24]
    cmp r8, rax
    jge .p1_kd
    vmovsd xmm4, [r14 + r8*8]
    vbroadcastsd ymm4, xmm4
    mov rax, [rbp-16]
    imul rax, r8
    lea rax, [rax*8 + rsi*8]
    add rax, r15
    vmovupd ymm5, [rax]
    vmulpd ymm5, ymm4, ymm5
    vaddpd ymm0, ymm0, ymm5
    inc r8
    jmp .p1_k
.p1_kd:
    vmovupd [rdi + rsi*8], ymm0
    add rsi, 4
    jmp .p1_j

.p1_js:
    mov rax, [rbp-16]
    cmp rsi, rax
    jge .p1_ni
    vxorpd xmm0, xmm0, xmm0
    xor r8, r8
.p1_jk:
    mov rax, [rbp-24]
    cmp r8, rax
    jge .p1_jd
    vmovsd xmm1, [r14 + r8*8]
    mov r9, [rbp-16]
    imul r9, r8
    lea r9, [r9*8 + rsi*8]
    add r9, r15
    vmovsd xmm2, [r9]
    vmulpd xmm1, xmm1, xmm2
    vaddpd xmm0, xmm0, xmm1
    inc r8
    jmp .p1_jk
.p1_jd:
    vmovsd [rdi + rsi*8], xmm0
    inc rsi
    jmp .p1_js

.p1_ni:
    inc rbx
    jmp .p1_i
.p1_done:

    ; ============================================================
    ; Phase 2: F[i][j] = sum_{k} C[i][k] * D[k][j]
    ; C: nj x nm, D: nm x nl, F: nj x nl
    ; ============================================================
    xor rbx, rbx
.p2_i:
    mov rax, [rbp-16]
    cmp rbx, rax
    jge .p2_done

    ; r14 = &C[i][0]
    mov r14, [rbp-80]
    mov rax, [rbp-40]
    imul rax, rbx
    lea r14, [r14 + rax*8]

    ; r15 = D base
    mov r15, [rbp-88]

    ; rdi = &F[i][0]
    mov rdi, [rbp-72]
    mov rax, [rbp-32]
    imul rax, rbx
    lea rdi, [rdi + rax*8]

    xor rsi, rsi
.p2_j:
    mov rax, [rbp-32]
    cmp rsi, rax
    jge .p2_ni

    mov rax, [rbp-32]
    sub rax, rsi
    cmp rax, 4
    jl .p2_js

    vpxor ymm0, ymm0, ymm0
    xor r8, r8
.p2_k:
    mov rax, [rbp-40]
    cmp r8, rax
    jge .p2_kd
    vmovsd xmm4, [r14 + r8*8]
    vbroadcastsd ymm4, xmm4
    mov rax, [rbp-32]
    imul rax, r8
    lea rax, [rax*8 + rsi*8]
    add rax, r15
    vmovupd ymm5, [rax]
    vmulpd ymm5, ymm4, ymm5
    vaddpd ymm0, ymm0, ymm5
    inc r8
    jmp .p2_k
.p2_kd:
    vmovupd [rdi + rsi*8], ymm0
    add rsi, 4
    jmp .p2_j

.p2_js:
    mov rax, [rbp-32]
    cmp rsi, rax
    jge .p2_ni
    vxorpd xmm0, xmm0, xmm0
    xor r8, r8
.p2_jk:
    mov rax, [rbp-40]
    cmp r8, rax
    jge .p2_jd
    vmovsd xmm1, [r14 + r8*8]
    mov r9, [rbp-32]
    imul r9, r8
    lea r9, [r9*8 + rsi*8]
    add r9, r15
    vmovsd xmm2, [r9]
    vmulpd xmm1, xmm1, xmm2
    vaddpd xmm0, xmm0, xmm1
    inc r8
    jmp .p2_jk
.p2_jd:
    vmovsd [rdi + rsi*8], xmm0
    inc rsi
    jmp .p2_js

.p2_ni:
    inc rbx
    jmp .p2_i
.p2_done:

    ; ============================================================
    ; Phase 3: G[i][j] = sum_{k} E[i][k] * F[k][j]
    ; E: ni x nj, F: nj x nl, G: ni x nl
    ; ============================================================
    xor rbx, rbx
.p3_i:
    mov rax, [rbp-8]
    cmp rbx, rax
    jge .p3_done

    ; r14 = &E[i][0]
    mov r14, [rbp-48]
    mov rax, [rbp-16]
    imul rax, rbx
    lea r14, [r14 + rax*8]

    ; r15 = F base
    mov r15, [rbp-72]

    ; rdi = &G[i][0]
    mov rdi, [rbp-96]
    mov rax, [rbp-32]
    imul rax, rbx
    lea rdi, [rdi + rax*8]

    xor rsi, rsi
.p3_j:
    mov rax, [rbp-32]
    cmp rsi, rax
    jge .p3_ni

    mov rax, [rbp-32]
    sub rax, rsi
    cmp rax, 4
    jl .p3_js

    vpxor ymm0, ymm0, ymm0
    xor r8, r8
.p3_k:
    mov rax, [rbp-16]
    cmp r8, rax
    jge .p3_kd
    vmovsd xmm4, [r14 + r8*8]
    vbroadcastsd ymm4, xmm4
    mov rax, [rbp-32]
    imul rax, r8
    lea rax, [rax*8 + rsi*8]
    add rax, r15
    vmovupd ymm5, [rax]
    vmulpd ymm5, ymm4, ymm5
    vaddpd ymm0, ymm0, ymm5
    inc r8
    jmp .p3_k
.p3_kd:
    vmovupd [rdi + rsi*8], ymm0
    add rsi, 4
    jmp .p3_j

.p3_js:
    mov rax, [rbp-32]
    cmp rsi, rax
    jge .p3_ni
    vxorpd xmm0, xmm0, xmm0
    xor r8, r8
.p3_jk:
    mov rax, [rbp-16]
    cmp r8, rax
    jge .p3_jd
    vmovsd xmm1, [r14 + r8*8]
    mov r9, [rbp-32]
    imul r9, r8
    lea r9, [r9*8 + rsi*8]
    add r9, r15
    vmovsd xmm2, [r9]
    vmulpd xmm1, xmm1, xmm2
    vaddpd xmm0, xmm0, xmm1
    inc r8
    jmp .p3_jk
.p3_jd:
    vmovsd [rdi + rsi*8], xmm0
    inc rsi
    jmp .p3_js

.p3_ni:
    inc rbx
    jmp .p3_i
.p3_done:

    vzeroupper
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    leave
    ret
