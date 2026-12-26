    .section .text
    .globl mm2
    .type mm2, @function

mm2:
    push rbp
    push r15
    push r14
    push r13
    push r12
    push rbx
    push r10
    push r11
    sub rsp, 32

    ; Save parameters into dedicated registers
    ; rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A
    ; [rsp+104]=B, [rsp+112]=C, [rsp+120]=D
    ; xmm0=alpha, xmm1=beta
    mov r12, rdi              ; r12 = ni
    mov r13, rsi              ; r13 = nj
    mov r14, rdx              ; r14 = nk
    mov rbx, rcx              ; rbx = nl
    mov r10, r8               ; r10 = tmp
    mov r11, r9               ; r11 = A
    mov r15, [rsp+104]        ; r15 = B
    mov r9,  [rsp+112]        ; r9  = C
    mov r8,  [rsp+120]        ; r8  = D

    ; Precompute strides in local stack slots
    mov rax, r13
    shl rax, 3
    mov [rsp+8], rax          ; [rsp+8] = nj*8  (B row stride)

    mov rax, rbx
    shl rax, 3
    mov [rsp+0], rax          ; [rsp+0] = nl*8  (C row stride)

    ; ========== PHASE 1: tmp = alpha * (A * B) ==========
    ; A: ni x nk, B: nk x nj, tmp: ni x nj
    ; tmp[i][j] = alpha * sum_{k=0}^{nk-1} A[i*nk+k] * B[k*nj+j]

    xor rcx, rcx                  ; i = 0
.p1_i:
    cmp rcx, r12                  ; i < ni?
    jge .p1_done

    ; A_row_base = &A[i][0] = A + i*nk*8
    mov rax, rcx
    imul rax, r14
    shl rax, 3
    add rax, r11
    mov [rsp+16], rax             ; save A_row_base

    ; tmp_row_base = &tmp[i][0] = tmp + i*nj*8
    mov rax, rcx
    imul rax, r13
    shl rax, 3
    add rax, r10
    mov [rsp+24], rax             ; save tmp_row_base

    xor rdi, rdi                  ; j = 0
.p1_j:
    cmp rdi, r13                  ; j < nj?
    jge .p1_i_next

    ; B_col_j = &B[0][j] = B + j*8
    mov rsi, r15
    mov rax, rdi
    shl rax, 3
    add rsi, rax

    ; A pointer = A_row_base
    mov rax, [rsp+16]

    ; Dot product: sum = 0; for k in 0..nk-1: sum += A[i][k] * B[k][j]
    xorpd xmm2, xmm2
    xor rbp, rbp                  ; k = 0
.p1_k:
    cmp rbp, r14                  ; k < nk?
    jge .p1_k_done

    movsd xmm3, [rax]             ; xmm3 = A[i][k]
    mulsd xmm3, [rsi]             ; xmm3 *= B[k][j]
    addsd xmm2, xmm3              ; sum += xmm3

    add rax, 8                    ; A_ptr += 8
    add rsi, [rsp+8]              ; B_ptr += nj*8
    inc rbp
    jmp .p1_k
.p1_k_done:

    ; tmp[i][j] = alpha * sum
    mov rax, [rsp+24]             ; tmp_row_base
    mov rdx, rdi
    shl rdx, 3
    add rax, rdx                  ; rax = &tmp[i][j]
    mulsd xmm2, xmm0              ; xmm2 = alpha * sum
    movsd [rax], xmm2

    inc rdi                       ; j++
    jmp .p1_j
.p1_i_next:
    inc rcx                       ; i++
    jmp .p1_i
.p1_done:

    ; ========== PHASE 2: D = beta * D + tmp * C ==========
    ; tmp: ni x nj, C: nj x nl, D: ni x nl
    ; D[i][j] = beta * D[i][j] + sum_{k=0}^{nj-1} tmp[i*nj+k] * C[k*nl+j]

    xor rcx, rcx                  ; i = 0
.p2_i:
    cmp rcx, r12                  ; i < ni?
    jge .p2_done

    ; tmp_row = &tmp[i][0] = tmp + i*nj*8
    mov rax, rcx
    imul rax, r13
    shl rax, 3
    add rax, r10
    mov [rsp+16], rax             ; save tmp_row

    ; D_row = &D[i][0] = D + i*nl*8
    mov rax, rcx
    imul rax, rbx
    shl rax, 3
    add rax, r8
    mov [rsp+24], rax             ; save D_row

    xor rdi, rdi                  ; j = 0
.p2_j:
    cmp rdi, rbx                  ; j < nl?
    jge .p2_i_next

    ; C_col_j = &C[0][j] = C + j*8
    mov rsi, r9
    mov rax, rdi
    shl rax, 3
    add rsi, rax

    ; D[i][j] address = D_row + j*8
    mov rdx, [rsp+24]
    mov rax, rdi
    shl rax, 3
    add rdx, rax

    ; Dot product: sum = 0; for k in 0..nj-1: sum += tmp[i][k] * C[k][j]
    xorpd xmm2, xmm2
    mov rax, [rsp+16]             ; rax = tmp_row
    xor rbp, rbp                  ; k = 0
.p2_k:
    cmp rbp, r13                  ; k < nj?
    jge .p2_k_done

    movsd xmm3, [rax]             ; xmm3 = tmp[i][k]
    mulsd xmm3, [rsi]             ; xmm3 *= C[k][j]
    addsd xmm2, xmm3              ; sum += xmm3

    add rax, 8                    ; tmp_ptr += 8
    add rsi, [rsp+0]              ; C_ptr += nl*8
    inc rbp
    jmp .p2_k
.p2_k_done:

    ; D[i][j] = beta * D[i][j] + sum
    movsd xmm3, [rdx]             ; xmm3 = D[i][j]
    mulsd xmm3, xmm1              ; xmm3 = beta * D[i][j]
    addsd xmm3, xmm2              ; xmm3 += sum
    movsd [rdx], xmm3             ; store back

    inc rdi                       ; j++
    jmp .p2_j
.p2_i_next:
    inc rcx                       ; i++
    jmp .p2_i
.p2_done:

    ; Epilogue
    add rsp, 32
    pop r11
    pop r10
    pop rbx
    pop r12
    pop r13
    pop r14
    pop r15
    pop rbp
    ret

    .size mm2, .-mm2
