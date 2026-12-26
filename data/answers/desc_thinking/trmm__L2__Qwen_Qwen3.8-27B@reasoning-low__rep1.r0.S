    .text
    .globl trmm
    .type trmm, @function

trmm:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    push r8
    push r9
    push r10
    push r11

    mov r12, rdi            ; m
    mov r13, rsi            ; n
    mov r14, rdx            ; A base pointer
    mov r15, rcx            ; B base pointer

    movsd xmm1, xmm0        ; xmm1 = alpha (scalar)
    vbroadcastsd ymm2, xmm0 ; ymm2 = [alpha, alpha, alpha, alpha]

    mov rax, 0              ; i = 0

.Lrow_loop:
    cmp rax, r12
    jae .Ldone

    ; rbx = &B[i][0] = B + i*n*8
    mov r10, r13
    imul r10, rax
    shl r10, 3
    lea rbx, [r15 + r10]

    mov rcx, 0              ; j = 0

.Lj_loop:
    cmp rcx, r13
    jge .Lnext_row

    ; Check if 4 elements remain for vector path
    mov r10, r13
    sub r10, rcx
    cmp r10, 4
    jl .Lscalar_tail

    ; ---- Vector: process 4 doubles at column rcx ----

    ; &B[i][rcx]
    mov r10, rcx
    shl r10, 3
    lea r10, [rbx + r10]

    ; ymm0 = B[i][rcx..rcx+3] * alpha
    vmulpd ymm0, [r10], ymm2

    ; rdx = &A[i+1][i] = A + (i+1)*m*8 + i*8
    mov r11, rax
    add r11, 1
    imul r11, r12
    shl r11, 3
    mov r10, rax
    shl r10, 3
    lea rdx, [r14 + r11 + r10]

    ; r9 = &B[i+1][rcx] = B + (i+1)*n*8 + rcx*8
    mov r11, rax
    add r11, 1
    imul r11, r13
    shl r11, 3
    mov r10, rcx
    shl r10, 3
    lea r9, [r15 + r11 + r10]

    mov r8, rax
    add r8, 1               ; k = i+1

    ; Strides for inner loop
    mov r10, r12
    shl r10, 3              ; A stride = m*8
    mov r11, r13
    shl r11, 3              ; B stride = n*8

.Lk_loop:
    cmp r8, r12
    jae .Lk_done

    ; ymm1 = broadcast(A[k][i] * alpha)
    movsd xmm0, [rdx]
    vmulsd xmm0, xmm1
    vbroadcastsd ymm1, xmm0

    ; ymm0 += ymm1 * B[k][rcx..rcx+3]
    vmulpd ymm3, ymm1, [r9]
    vaddpd ymm0, ymm0, ymm3

    add rdx, r10
    add r9, r11
    inc r8
    jmp .Lk_loop

.Lk_done:
    ; Store result back to B[i][rcx..rcx+3]
    mov r10, rcx
    shl r10, 3
    lea r10, [rbx + r10]
    vmovupd [r10], ymm0

    add rcx, 4
    jmp .Lj_loop

    ; ---- Scalar tail: 1 to 3 remaining elements ----
.Lscalar_tail:
.Lscalar_j:
    cmp rcx, r13
    jge .Lnext_row

    ; acc = B[i][rcx]
    mov r10, rcx
    shl r10, 3
    lea r10, [rbx + r10]
    movsd xmm0, [r10]

    ; rdx = &A[i+1][i]
    mov r11, rax
    add r11, 1
    imul r11, r12
    shl r11, 3
    mov r10, rax
    shl r10, 3
    lea rdx, [r14 + r11 + r10]

    ; r9 = &B[i+1][rcx]
    mov r11, rax
    add r11, 1
    imul r11, r13
    shl r11, 3
    mov r10, rcx
    shl r10, 3
    lea r9, [r15 + r11 + r10]

    mov r8, rax
    add r8, 1

    mov r10, r12
    shl r10, 3              ; A stride
    mov r11, r13
    shl r11, 3              ; B stride

.Lscalar_k:
    cmp r8, r12
    jae .Lscalar_k_done

    ; acc += A[k][i] * B[k][rcx]
    movsd xmm3, [rdx]
    mulsd xmm3, [r9]
    addsd xmm0, xmm3

    add rdx, r10
    add r9, r11
    inc r8
    jmp .Lscalar_k

.Lscalar_k_done:
    ; B[i][rcx] = acc * alpha
    mulsd xmm0, xmm1
    mov r10, rcx
    shl r10, 3
    lea r10, [rbx + r10]
    movsd [r10], xmm0

    add rcx, 1
    jmp .Lscalar_j

.Lnext_row:
    inc rax
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    pop r11
    pop r10
    pop r9
    pop r8
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

    .size trmm, .-trmm
