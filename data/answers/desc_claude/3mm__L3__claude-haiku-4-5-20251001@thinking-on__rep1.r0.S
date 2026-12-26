.section .text
.globl mm3

# void mm3(long ni, long nj, long nk, long nl, long nm, double *E,
#          const double *A, const double *B, double *F, const double *C,
#          const double *D, double *G)
#
# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
# [rbp+16]=A, [rbp+24]=B, [rbp+32]=F, [rbp+40]=C, [rbp+48]=D, [rbp+56]=G

mm3:
    push rbp
    mov rbp, rsp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 16
    
    # Save E and nl on the stack
    mov [rsp+0], r9   # E pointer
    mov [rsp+8], rcx  # nl value
    
    # Load input pointers for Step 1
    mov r10, [rbp+16]  # A
    mov r11, [rbp+24]  # B
    
    # Step 1: E = A * B (ni x nk * nk x nj = ni x nj)
    xor rax, rax  # i loop counter
.L1_i:
    cmp rax, rdi  # i < ni?
    jge .L1_i_end
    
    xor rbx, rbx  # j loop counter
.L1_j:
    cmp rbx, rsi  # j < nj?
    jge .L1_j_end
    
    pxor xmm0, xmm0  # accumulator = 0
    xor rcx, rcx  # k loop counter
    
.L1_k:
    cmp rcx, rdx  # k < nk?
    jge .L1_k_end
    
    # Load A[i*nk+k]
    mov r12, rax
    imul r12, rdx
    add r12, rcx
    movsd xmm1, [r10 + r12*8]
    
    # Load B[k*nj+j]
    mov r12, rcx
    imul r12, rsi
    add r12, rbx
    movsd xmm2, [r11 + r12*8]
    
    # Multiply and accumulate
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc rcx
    jmp .L1_k
    
.L1_k_end:
    # Store E[i*nj+j]
    mov r12, rax
    imul r12, rsi
    add r12, rbx
    mov r13, [rsp+0]  # Load E pointer
    movsd [r13 + r12*8], xmm0
    
    inc rbx
    jmp .L1_j
    
.L1_j_end:
    inc rax
    jmp .L1_i
    
.L1_i_end:
    
    # Step 2: F = C * D (nj x nm * nm x nl = nj x nl)
    mov r10, [rbp+40]  # C
    mov r11, [rbp+48]  # D
    mov r12, [rbp+32]  # F (output)
    
    mov r13, [rsp+8]   # Load nl
    
    xor rax, rax  # i loop counter
.L2_i:
    cmp rax, rsi  # i < nj?
    jge .L2_i_end
    
    xor rbx, rbx  # j loop counter
.L2_j:
    cmp rbx, r13  # j < nl?
    jge .L2_j_end
    
    pxor xmm0, xmm0  # accumulator = 0
    xor rcx, rcx  # k loop counter
    
.L2_k:
    cmp rcx, r8  # k < nm?
    jge .L2_k_end
    
    # Load C[i*nm+k]
    mov r14, rax
    imul r14, r8
    add r14, rcx
    movsd xmm1, [r10 + r14*8]
    
    # Load D[k*nl+j]
    mov r14, rcx
    imul r14, r13
    add r14, rbx
    movsd xmm2, [r11 + r14*8]
    
    # Multiply and accumulate
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc rcx
    jmp .L2_k
    
.L2_k_end:
    # Store F[i*nl+j]
    mov r14, rax
    imul r14, r13
    add r14, rbx
    movsd [r12 + r14*8], xmm0
    
    inc rbx
    jmp .L2_j
    
.L2_j_end:
    inc rax
    jmp .L2_i
    
.L2_i_end:
    
    # Step 3: G = E * F (ni x nj * nj x nl = ni x nl)
    mov r15, [rbp+56]  # G (output)
    mov r13, [rsp+0]   # E (input)
    mov r14, [rsp+8]   # nl
    
    xor rax, rax  # i loop counter
.L3_i:
    cmp rax, rdi  # i < ni?
    jge .L3_i_end
    
    xor rbx, rbx  # j loop counter
.L3_j:
    cmp rbx, r14  # j < nl?
    jge .L3_j_end
    
    pxor xmm0, xmm0  # accumulator = 0
    xor rcx, rcx  # k loop counter
    
.L3_k:
    cmp rcx, rsi  # k < nj?
    jge .L3_k_end
    
    # Load E[i*nj+k]
    mov r10, rax
    imul r10, rsi
    add r10, rcx
    movsd xmm1, [r13 + r10*8]
    
    # Load F[k*nl+j]
    mov r10, rcx
    imul r10, r14
    add r10, rbx
    movsd xmm2, [r12 + r10*8]
    
    # Multiply and accumulate
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc rcx
    jmp .L3_k
    
.L3_k_end:
    # Store G[i*nl+j]
    mov r10, rax
    imul r10, r14
    add r10, rbx
    movsd [r15 + r10*8], xmm0
    
    inc rbx
    jmp .L3_j
    
.L3_j_end:
    inc rax
    jmp .L3_i
    
.L3_i_end:
    
    add rsp, 16
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    ret
