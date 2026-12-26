.section .text
.globl mm3

mm3:
    # Arguments (System V AMD64 ABI):
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # [rsp+8] = A, [rsp+16] = B, [rsp+24] = F, [rsp+32] = C, [rsp+40] = D, [rsp+48] = G
    
    push rbp
    mov rbp, rsp
    
    # Save callee-saved registers we'll use to hold dimension values
    push r12
    push r13
    push r14
    push r15
    
    # Save dimension arguments in callee-saved registers
    mov r12d, edi       # r12d = ni
    mov r13d, esi       # r13d = nj
    mov r14d, edx       # r14d = nk
    mov r15d, ecx       # r15d = nl
    # r8d already has nm
    
    # Load pointer arguments
    mov r10, [rbp+16]   # r10 = A
    mov r11, [rbp+24]   # r11 = B
    # r9 already has E
    
    # === PHASE 1: E = A * B ===
    # A: ni x nk, B: nk x nj, E: ni x nj
    
    xor rax, rax        # rax = i (row counter)
.phase1_loop_i:
    cmp rax, r12        # i < ni?
    jge .phase2
    
    xor rcx, rcx        # rcx = j (column counter)
.phase1_loop_j:
    cmp rcx, r13        # j < nj?
    jge .phase1_next_i
    
    xorpd xmm0, xmm0    # accumulator = 0.0
    xor rdx, rdx        # rdx = k (sum counter)
    
.phase1_loop_k:
    cmp rdx, r14        # k < nk?
    jge .phase1_store
    
    # Load A[i*nk + k]
    mov rsi, rax
    imul rsi, r14       # rsi = i*nk
    add rsi, rdx        # rsi = i*nk + k
    movsd xmm1, [r10 + rsi*8]
    
    # Load B[k*nj + j]
    mov rsi, rdx
    imul rsi, r13       # rsi = k*nj
    add rsi, rcx        # rsi = k*nj + j
    movsd xmm2, [r11 + rsi*8]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc rdx
    jmp .phase1_loop_k
    
.phase1_store:
    # Store E[i*nj + j]
    mov rsi, rax
    imul rsi, r13       # rsi = i*nj
    add rsi, rcx        # rsi = i*nj + j
    movsd [r9 + rsi*8], xmm0
    
    inc rcx
    jmp .phase1_loop_j
    
.phase1_next_i:
    inc rax
    jmp .phase1_loop_i
    
.phase2:
    # === PHASE 2: F = C * D ===
    # C: nj x nm, D: nm x nl, F: nj x nl
    
    mov rbx, [rbp+32]   # rbx = F
    mov r10, [rbp+40]   # r10 = C
    mov r11, [rbp+48]   # r11 = D
    
    xor rax, rax        # rax = i (row counter)
.phase2_loop_i:
    cmp rax, r13        # i < nj?
    jge .phase3
    
    xor rcx, rcx        # rcx = j (column counter)
.phase2_loop_j:
    cmp rcx, r15        # j < nl?
    jge .phase2_next_i
    
    xorpd xmm0, xmm0    # accumulator = 0.0
    xor rdx, rdx        # rdx = k (sum counter)
    
.phase2_loop_k:
    cmp rdx, r8         # k < nm?
    jge .phase2_store
    
    # Load C[i*nm + k]
    mov rsi, rax
    imul rsi, r8        # rsi = i*nm
    add rsi, rdx        # rsi = i*nm + k
    movsd xmm1, [r10 + rsi*8]
    
    # Load D[k*nl + j]
    mov rsi, rdx
    imul rsi, r15       # rsi = k*nl
    add rsi, rcx        # rsi = k*nl + j
    movsd xmm2, [r11 + rsi*8]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc rdx
    jmp .phase2_loop_k
    
.phase2_store:
    # Store F[i*nl + j]
    mov rsi, rax
    imul rsi, r15       # rsi = i*nl
    add rsi, rcx        # rsi = i*nl + j
    movsd [rbx + rsi*8], xmm0
    
    inc rcx
    jmp .phase2_loop_j
    
.phase2_next_i:
    inc rax
    jmp .phase2_loop_i
    
.phase3:
    # === PHASE 3: G = E * F ===
    # E: ni x nj, F: nj x nl, G: ni x nl
    
    mov rbx, [rbp+56]   # rbx = G
    mov r10, [rbp+32]   # r10 = F
    
    xor rax, rax        # rax = i (row counter)
.phase3_loop_i:
    cmp rax, r12        # i < ni?
    jge .done
    
    xor rcx, rcx        # rcx = j (column counter)
.phase3_loop_j:
    cmp rcx, r15        # j < nl?
    jge .phase3_next_i
    
    xorpd xmm0, xmm0    # accumulator = 0.0
    xor rdx, rdx        # rdx = k (sum counter)
    
.phase3_loop_k:
    cmp rdx, r13        # k < nj?
    jge .phase3_store
    
    # Load E[i*nj + k]
    mov rsi, rax
    imul rsi, r13       # rsi = i*nj
    add rsi, rdx        # rsi = i*nj + k
    movsd xmm1, [r9 + rsi*8]
    
    # Load F[k*nl + j]
    mov rsi, rdx
    imul rsi, r15       # rsi = k*nl
    add rsi, rcx        # rsi = k*nl + j
    movsd xmm2, [r10 + rsi*8]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc rdx
    jmp .phase3_loop_k
    
.phase3_store:
    # Store G[i*nl + j]
    mov rsi, rax
    imul rsi, r15       # rsi = i*nl
    add rsi, rcx        # rsi = i*nl + j
    movsd [rbx + rsi*8], xmm0
    
    inc rcx
    jmp .phase3_loop_j
    
.phase3_next_i:
    inc rax
    jmp .phase3_loop_i
    
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    ret
