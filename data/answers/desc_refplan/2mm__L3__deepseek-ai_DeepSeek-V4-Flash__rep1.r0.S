/* mm2.S */
.intel_syntax noprefix
.text
.globl mm2
mm2:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15

    // Load B, C, D from stack
    mov r10, [rsp+56]   // B
    mov r11, [rsp+64]   // C
    mov r12, [rsp+72]   // D

    // Phase 1: tmp = alpha * A * B
    // INPUT: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A
    mov rbx, 0              // i
loop_i1:
    cmp rbx, rdi
    jge end_i1

    // Calculate row ptrs
    mov rax, rsi            // nj
    imul rax, 8
    lea r13, [r8 + rbx*rax]  // tmp row i
    mov rax, rdx            // nk
    imul rax, 8
    lea r14, [r9 + rbx*rax]  // A row i

    // Zero tmp row
    mov rax, 0              // j
zero_tmp_row:
    cmp rax, rsi
    jge end_zero_tmp_row
    movsd [r13 + rax*8], xmm0   // use xmm0 as zero (alpha not needed here)
    add rax, 1
    jmp zero_tmp_row
end_zero_tmp_row:

    // k loop
    mov rbp, 0              // k
loop_k1:
    cmp rbp, rdx
    jge end_k1

    // s = alpha * A[i][k]
    movsd xmm2, [r14 + rbp*8]
    mulsd xmm2, xmm0
    vbroadcastsd ymm3, xmm2

    // B row k
    mov rax, rbp
    imul rax, rsi
    lea r15, [r10 + rax*8]

    // j vector loop
    mov rax, 0
    mov r9, rsi
    and r9, -4               // nj & -4
vector_j1:
    cmp rax, r9
    jge scalar_j1
    vmovupd ymm4, [r13 + rax*8]
    vmovupd ymm5, [r15 + rax*8]
    vmulpd ymm5, ymm5, ymm3
    vaddpd ymm4, ymm4, ymm5
    vmovupd [r13 + rax*8], ymm4
    add rax, 4
    jmp vector_j1

scalar_j1:
    cmp rax, rsi
    jge end_scalar_j1
    movsd xmm4, [r13 + rax*8]
    movsd xmm5, [r15 + rax*8]
    mulsd xmm5, xmm2
    addsd xmm4, xmm5
    movsd [r13 + rax*8], xmm4
    inc rax
    jmp scalar_j1
end_scalar_j1:

    inc rbp
    jmp loop_k1
end_k1:

    inc rbx
    jmp loop_i1
end_i1:

    // Phase 2: D = beta*D + tmp*C
    mov rbx, 0              // i
loop_i2:
    cmp rbx, rdi
    jge end_i2

    // row ptrs
    mov rax, rcx            // nl
    imul rax, 8
    lea r13, [r8 + rbx*rsi*8]    // tmp row i
    lea r14, [r12 + rbx*rax]     // D row i

    // scale D row by beta
    vbroadcastsd ymm3, xmm1
    mov rax, 0
    mov r9, rcx
    and r9, -4
vector_scale:
    cmp rax, r9
    jge scalar_scale
    vmovupd ymm4, [r14 + rax*8]
    vmulpd ymm4, ymm4, ymm3
    vmovupd [r14 + rax*8], ymm4
    add rax, 4
    jmp vector_scale
scalar_scale:
    cmp rax, rcx
    jge end_scalar_scale
    movsd xmm4, [r14 + rax*8]
    mulsd xmm4, xmm1
    movsd [r14 + rax*8], xmm4
    inc rax
    jmp scalar_scale
end_scalar_scale:

    // j loop
    mov rbp, 0              // j
loop_j2:
    cmp rbp, rsi
    jge end_j2

    // broadcast tmp[i][j]
    movsd xmm2, [r13 + rbp*8]
    vbroadcastsd ymm3, xmm2

    // C row j
    mov rax, rbp
    imul rax, rcx
    lea r15, [r11 + rax*8]

    // l vector loop
    mov rax, 0
    mov r9, rcx
    and r9, -4
vector_l:
    cmp rax, r9
    jge scalar_l
    vmovupd ymm4, [r14 + rax*8]
    vmovupd ymm5, [r15 + rax*8]
    vmulpd ymm5, ymm5, ymm3
    vaddpd ymm4, ymm4, ymm5
    vmovupd [r14 + rax*8], ymm4
    add rax, 4
    jmp vector_l
scalar_l:
    cmp rax, rcx
    jge end_scalar_l
    movsd xmm4, [r14 + rax*8]
    movsd xmm5, [r15 + rax*8]
    mulsd xmm5, xmm2
    addsd xmm4, xmm5
    movsd [r14 + rax*8], xmm4
    inc rax
    jmp scalar_l
end_scalar_l:

    inc rbp
    jmp loop_j2
end_j2:

    inc rbx
    jmp loop_i2
end_i2:

    vzeroupper
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
