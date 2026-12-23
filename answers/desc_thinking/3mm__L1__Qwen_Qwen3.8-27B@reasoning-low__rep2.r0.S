.globl mm3
.text

mm3:
    push rbp
    mov rbp, rsp
    sub rsp, 80

    ; Save arguments to stack frame
    mov [rbp-8],  r9         ; E
    mov [rbp-16], [rbp+8]   ; A
    mov [rbp-24], [rbp+16]  ; B
    mov [rbp-32], [rbp+24]  ; F
    mov [rbp-40], [rbp+32]  ; C
    mov [rbp-48], [rbp+40]  ; D
    mov [rbp-56], [rbp+48]  ; G
    mov [rbp-64], r8        ; nm

    ; Integer sizes in callee-saved registers
    mov r12, rdi            ; ni
    mov r13, rsi            ; nj
    mov r14, rdx            ; nk
    mov r15, rcx            ; nl
    mov rbx, r8             ; nm

    ; =====================================================
    ; Phase 1: E = A * B
    ; A: ni x nk (row stride nk), B: nk x nj (row stride nj)
    ; E: ni x nj (row stride nj)
    ; =====================================================
    mov r8,  [rbp-8]        ; E base
    mov r9,  [rbp-16]      ; A base
    mov r10, [rbp-24]      ; B base

    xor rdi, rdi            ; i = 0
.p1_i:
    cmp rdi, r12
    jge .p1_done

    lea rax, [r8 + rdi*r13*8]   ; &E[i][0]

    ; Zero row i of E
    xor r11, r11
    mov rcx, r13
.p1_zero:
    test rcx, rcx
    jz .p1_zero_done
    cmp rcx, 4
    jb .p1_zero_one
    vxorpd ymm0, ymm0, ymm0
    vmovupd [rax + r11*8], ymm0
    add r11, 4
    sub rcx, 4
    jmp .p1_zero
.p1_zero_one:
    xorpd xmm0, xmm0
    movsd [rax + r11*8], xmm0
    inc r11
    dec rcx
    jmp .p1_zero
.p1_zero_done:

    ; k-loop
    xor rcx, rcx
.p1_k:
    cmp rcx, r14
    jge .p1_k_done

    movsd xmm0, [r9 + rdi*r14*8 + rcx*8]  ; A[i][k]
    vbroadcastsd ymm0, xmm0

    lea r11, [r10 + rcx*r13*8]   ; &B[k][0]

    ; j-loop, 4 at a time
    xor rsi, rsi
    mov rdx, r13
    shr rdx, 2
.p1_j4:
    test rdx, rdx
    jz .p1_j4_done
    vmulpd ymm1, [r11 + rsi*8], ymm0
    vaddpd ymm1, [rax + rsi*8], ymm1
    vmovupd [rax + rsi*8], ymm1
    add rsi, 4
    dec rdx
    jmp .p1_j4
.p1_j4_done:

    ; j-remainder (scalar)
    mov rdx, r13
    and rdx, 3
.p1_jrem:
    test rdx, rdx
    jz .p1_jrem_done
    movsd xmm1, [r11 + rsi*8]
    mulsd xmm1, xmm0
    addsd [rax + rsi*8], xmm1
    inc rsi
    dec rdx
    jmp .p1_jrem
.p1_jrem_done:

    inc rcx
    jmp .p1_k
.p1_k_done:

    inc rdi
    jmp .p1_i
.p1_done:

    ; =====================================================
    ; Phase 2: F = C * D
    ; C: nj x nm (row stride nm), D: nm x nl (row stride nl)
    ; F: nj x nl (row stride nl)
    ; =====================================================
    mov r8,  [rbp-32]      ; F base
    mov r9,  [rbp-40]      ; C base
    mov r10, [rbp-48]      ; D base

    xor rdi, rdi            ; i = 0
.p2_i:
    cmp rdi, r13
    jge .p2_done

    lea rax, [r8 + rdi*r15*8]   ; &F[i][0]

    ; Zero row i of F
    xor r11, r11
    mov rcx, r15
.p2_zero:
    test rcx, rcx
    jz .p2_zero_done
    cmp rcx, 4
    jb .p2_zero_one
    vxorpd ymm0, ymm0, ymm0
    vmovupd [rax + r11*8], ymm0
    add r11, 4
    sub rcx, 4
    jmp .p2_zero
.p2_zero_one:
    xorpd xmm0, xmm0
    movsd [rax + r11*8], xmm0
    inc r11
    dec rcx
    jmp .p2_zero
.p2_zero_done:

    ; k-loop (over nm)
    xor rcx, rcx
.p2_k:
    cmp rcx, rbx
    jge .p2_k_done

    movsd xmm0, [r9 + rdi*rbx*8 + rcx*8]  ; C[i][k]
    vbroadcastsd ymm0, xmm0

    lea r11, [r10 + rcx*r15*8]   ; &D[k][0]

    ; j-loop, 4 at a time
    xor rsi, rsi
    mov rdx, r15
    shr rdx, 2
.p2_j4:
    test rdx, rdx
    jz .p2_j4_done
    vmulpd ymm1, [r11 + rsi*8], ymm0
    vaddpd ymm1, [rax + rsi*8], ymm1
    vmovupd [rax + rsi*8], ymm1
    add rsi, 4
    dec rdx
    jmp .p2_j4
.p2_j4_done:

    ; j-remainder (scalar)
    mov rdx, r15
    and rdx, 3
.p2_jrem:
    test rdx, rdx
    jz .p2_jrem_done
    movsd xmm1, [r11 + rsi*8]
    mulsd xmm1, xmm0
    addsd [rax + rsi*8], xmm1
    inc rsi
    dec rdx
    jmp .p2_jrem
.p2_jrem_done:

    inc rcx
    jmp .p2_k
.p2_k_done:

    inc rdi
    jmp .p2_i
.p2_done:

    ; =====================================================
    ; Phase 3: G = E * F
    ; E: ni x nj (row stride nj), F: nj x nl (row stride nl)
    ; G: ni x nl (row stride nl)
    ; =====================================================
    mov r8,  [rbp-8]        ; E base
    mov r9,  [rbp-32]      ; F base
    mov r10, [rbp-56]      ; G base

    xor rdi, rdi            ; i = 0
.p3_i:
    cmp rdi, r12
    jge .p3_done

    lea rax, [r10 + rdi*r15*8]   ; &G[i][0]

    ; Zero row i of G
    xor r11, r11
    mov rcx, r15
.p3_zero:
    test rcx, rcx
    jz .p3_zero_done
    cmp rcx, 4
    jb .p3_zero_one
    vxorpd ymm0, ymm0, ymm0
    vmovupd [rax + r11*8], ymm0
    add r11, 4
    sub rcx, 4
    jmp .p3_zero
.p3_zero_one:
    xorpd xmm0, xmm0
    movsd [rax + r11*8], xmm0
    inc r11
    dec rcx
    jmp .p3_zero
.p3_zero_done:

    ; k-loop (over nj)
    xor rcx, rcx
.p3_k:
    cmp rcx, r13
    jge .p3_k_done

    movsd xmm0, [r8 + rdi*r13*8 + rcx*8]  ; E[i][k]
    vbroadcastsd ymm0, xmm0

    lea r11, [r9 + rcx*r15*8]   ; &F[k][0]

    ; j-loop, 4 at a time
    xor rsi, rsi
    mov rdx, r15
    shr rdx, 2
.p3_j4:
    test rdx, rdx
    jz .p3_j4_done
    vmulpd ymm1, [r11 + rsi*8], ymm0
    vaddpd ymm1, [rax + rsi*8], ymm1
    vmovupd [rax + rsi*8], ymm1
    add rsi, 4
    dec rdx
    jmp .p3_j4
.p3_j4_done:

    ; j-remainder (scalar)
    mov rdx, r15
    and rdx, 3
.p3_jrem:
    test rdx, rdx
    jz .p3_jrem_done
    movsd xmm1, [r11 + rsi*8]
    mulsd xmm1, xmm0
    addsd [rax + rsi*8], xmm1
    inc rsi
    dec rdx
    jmp .p3_jrem
.p3_jrem_done:

    inc rcx
    jmp .p3_k
.p3_k_done:

    inc rdi
    jmp .p3_i
.p3_done:

    vzeroupper
    leave
    ret
