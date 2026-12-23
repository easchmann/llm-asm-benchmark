.globl mm2
mm2:
    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A
    # [rsp+8] = B, [rsp+16] = C, [rsp+24] = D (before any push/sub)
    
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 8
    
    # Load B, C, D from stack
    # After 5 pushes (40 bytes) and sub 8: offsets are +56, +64, +72
    mov r10, [rsp + 56]   # B
    mov r11, [rsp + 64]   # C
    mov r12, [rsp + 72]   # D
    
    # Phase 1: Compute tmp = alpha * A * B
    # tmp[i*nj+j] = alpha * sum(A[i*nk+k] * B[k*nj+j])
    
    xor rax, rax  # i = 0
.Li_tmp:
    cmp rax, rdi  # i < ni?
    jge .Li_tmp_done
    
    xor r13, r13  # j = 0
.Lj_tmp:
    cmp r13, rsi  # j < nj?
    jge .Lj_tmp_done
    
    xorpd xmm2, xmm2  # sum = 0
    xor r14, r14  # k = 0
.Lk_tmp:
    cmp r14, rdx  # k < nk?
    jge .Lk_tmp_done
    
    # Load A[i*nk+k]
    mov r15, rax
    imul r15, rdx
    add r15, r14
    movsd xmm3, [r9 + r15*8]
    
    # Load B[k*nj+j]
    mov r15, r14
    imul r15, rsi
    add r15, r13
    movsd xmm4, [r10 + r15*8]
    
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    inc r14
    jmp .Lk_tmp
    
.Lk_tmp_done:
    # Multiply by alpha
    mulsd xmm2, xmm0
    
    # Store tmp[i*nj+j]
    mov r15, rax
    imul r15, rsi
    add r15, r13
    movsd [r8 + r15*8], xmm2
    
    inc r13
    jmp .Lj_tmp
    
.Lj_tmp_done:
    inc rax
    jmp .Li_tmp
    
.Li_tmp_done:
    # Phase 2: Compute D = tmp * C + beta * D
    # D[i*nl+l] = sum(tmp[i*nj+j] * C[j*nl+l]) + beta*D[i*nl+l]
    
    xor rax, rax  # i = 0
.Li_d:
    cmp rax, rdi  # i < ni?
    jge .Li_d_done
    
    xor r13, r13  # l = 0
.Ll_d:
    cmp r13, rcx  # l < nl?
    jge .Ll_d_done
    
    xorpd xmm2, xmm2  # sum = 0
    xor r14, r14  # j = 0
.Lj_d:
    cmp r14, rsi  # j < nj?
    jge .Lj_d_done
    
    # Load tmp[i*nj+j]
    mov r15, rax
    imul r15, rsi
    add r15, r14
    movsd xmm3, [r8 + r15*8]
    
    # Load C[j*nl+l]
    mov r15, r14
    imul r15, rcx
    add r15, r13
    movsd xmm4, [r11 + r15*8]
    
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    inc r14
    jmp .Lj_d
    
.Lj_d_done:
    # Compute index i*nl+l
    mov r15, rax
    imul r15, rcx
    add r15, r13
    
    # Load D[i*nl+l]
    movsd xmm3, [r12 + r15*8]
    
    # Compute beta * D[i*nl+l]
    mulsd xmm3, xmm1
    
    # D[i*nl+l] = sum + beta*D[i*nl+l]
    addsd xmm2, xmm3
    movsd [r12 + r15*8], xmm2
    
    inc r13
    jmp .Ll_d
    
.Ll_d_done:
    inc rax
    jmp .Li_d
    
.Li_d_done:
    add rsp, 8
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
