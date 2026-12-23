.section .text
.globl mm2
.type mm2, @function
mm2:
    # Prologue: save callee-saved registers
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15

    # Load stack arguments: B, C, D (after 48 bytes of pushes)
    mov r10, 56(%rsp)    # B
    mov r11, 64(%rsp)    # C
    mov r12, 72(%rsp)    # D

    # Registers on entry:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A

    # Broadcast beta to ymm3 for phase 2
    vbroadcastsd ymm3, xmm1

    # Phase 1: tmp = alpha * A * B
    # Initialize row pointers
    mov r13, r8          # tmp row pointer
    mov r14, r9          # A row pointer
    # nj_rounded = nj & -4
    mov r9, rsi
    and r9, -4

    # Zero vector register for clearing tmp
    vxorpd ymm4, ymm4, ymm4

    # Outer loop over i (rows of tmp and A)
    xor rbx, rbx         # i = 0
.phase1_outer_loop:
    # Zero tmp row i (length nj)
    test r9, r9
    jz .phase1_zero_scalar
    xor rax, rax         # j = 0
.phase1_zero_vec:
    vmovupd [r13 + rax*8], ymm4
    add rax, 4
    cmp rax, r9
    jne .phase1_zero_vec
.phase1_zero_scalar:
    mov rax, r9
    cmp rax, rsi
    jge .phase1_zero_done
.phase1_zero_scalar_loop:
    vxorpd xmm5, xmm5, xmm5
    vmovsd [r13 + rax*8], xmm5
    inc rax
    cmp rax, rsi
    jne .phase1_zero_scalar_loop
.phase1_zero_done:

    # Middle loop over k (columns of A / rows of B)
    xor rbp, rbp         # k = 0
    mov r15, r10         # B row pointer = B base
.phase1_middle_loop:
    # Load A[i][k], multiply by alpha, broadcast
    vmovsd xmm2, [r14 + rbp*8]
    vmulsd xmm2, xmm2, xmm0
    vbroadcastsd ymm2, xmm2

    # Inner loop over j (vector part, step 4)
    test r9, r9
    jz .phase1_inner_scalar
    xor rax, rax         # j = 0
.phase1_inner_vec:
    vmovupd ymm4, [r15 + rax*8]      # B[k][j:j+3]
    vmovupd ymm5, [r13 + rax*8]      # tmp[i][j:j+3]
    vmulpd ymm4, ymm2, ymm4          # ymm4 = s * B[k][j:j+3]
    vaddpd ymm5, ymm5, ymm4          # tmp += s * B
    vmovupd [r13 + rax*8], ymm5
    add rax, 4
    cmp rax, r9
    jne .phase1_inner_vec

.phase1_inner_scalar:
    # Scalar tail for j
    mov rax, r9
    cmp rax, rsi
    jge .phase1_inner_done
.phase1_inner_scalar_loop:
    vmovsd xmm4, [r15 + rax*8]
    vmulsd xmm4, xmm2, xmm4
    vaddsd xmm4, [r13 + rax*8], xmm4
    vmovsd [r13 + rax*8], xmm4
    inc rax
    cmp rax, rsi
    jne .phase1_inner_scalar_loop
.phase1_inner_done:

    # Next k
    inc rbp
    cmp rbp, rdx
    jne .phase1_middle_loop_continue
    jmp .phase1_outer_loop_continue
.phase1_middle_loop_continue:
    lea r15, [r15 + rsi*8]    # advance B row pointer by nj*8
    jmp .phase1_middle_loop

.phase1_outer_loop_continue:
    lea r13, [r13 + rsi*8]    # advance tmp row pointer by nj*8
    lea r14, [r14 + rdx*8]    # advance A row pointer by nk*8
    inc rbx
    cmp rbx, rdi
    jne .phase1_outer_loop

    # Phase 2: D = beta * D + tmp * C
    # Reset tmp row pointer to base, D row pointer to D base
    mov r13, r8
    mov r14, r12
    # nl_rounded = nl & -4
    mov r9, rcx
    and r9, -4

    xor rbx, rbx         # i = 0
.phase2_outer_loop:
    # Scale D row i by beta
    test r9, r9
    jz .phase2_scale_scalar
    xor rax, rax         # l = 0
.phase2_scale_vec:
    vmovupd ymm4, [r14 + rax*8]
    vmulpd ymm4, ymm4, ymm3
    vmovupd [r14 + rax*8], ymm4
    add rax, 4
    cmp rax, r9
    jne .phase2_scale_vec
.phase2_scale_scalar:
    mov rax, r9
    cmp rax, rcx
    jge .phase2_scale_done
.phase2_scale_scalar_loop:
    vmovsd xmm4, [r14 + rax*8]
    vmulsd xmm4, xmm4, xmm1
    vmovsd [r14 + rax*8], xmm4
    inc rax
    cmp rax, rcx
    jne .phase2_scale_scalar_loop
.phase2_scale_done:

    # Middle loop over j (rows of tmp and C)
    xor rbp, rbp         # j = 0
    mov r15, r11         # C row pointer = C base
.phase2_middle_loop:
    # Load tmp[i][j], broadcast
    vmovsd xmm2, [r13 + rbp*8]
    vbroadcastsd ymm2, xmm2

    # Inner loop over l (vector part, step 4)
    test r9, r9
    jz .phase2_inner_scalar
    xor rax, rax         # l = 0
.phase2_inner_vec:
    vmovupd ymm4, [r15 + rax*8]      # C[j][l:l+3]
    vmovupd ymm5, [r14 + rax*8]      # D[i][l:l+3]
    vmulpd ymm4, ymm2, ymm4          # ymm4 = tmp[i][j] * C[j][l:l+3]
    vaddpd ymm5, ymm5, ymm4          # D += tmp * C
    vmovupd [r14 + rax*8], ymm5
    add rax, 4
    cmp rax, r9
    jne .phase2_inner_vec

.phase2_inner_scalar:
    # Scalar tail for l
    mov rax, r9
    cmp rax, rcx
    jge .phase2_inner_done
.phase2_inner_scalar_loop:
    vmovsd xmm4, [r15 + rax*8]
    vmulsd xmm4, xmm2, xmm4
    vaddsd xmm4, [r14 + rax*8], xmm4
    vmovsd [r14 + rax*8], xmm4
    inc rax
    cmp rax, rcx
    jne .phase2_inner_scalar_loop
.phase2_inner_done:

    # Next j
    inc rbp
    cmp rbp, rsi
    jne .phase2_middle_loop_continue
    jmp .phase2_outer_loop_continue
.phase2_middle_loop_continue:
    lea r15, [r15 + rcx*8]    # advance C row pointer by nl*8
    jmp .phase2_middle_loop

.phase2_outer_loop_continue:
    lea r13, [r13 + rsi*8]    # advance tmp row pointer by nj*8
    lea r14, [r14 + rcx*8]    # advance D row pointer by nl*8
    inc rbx
    cmp rbx, rdi
    jne .phase2_outer_loop

    # Epilogue
    vzeroupper
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
.size mm2, .-mm2
