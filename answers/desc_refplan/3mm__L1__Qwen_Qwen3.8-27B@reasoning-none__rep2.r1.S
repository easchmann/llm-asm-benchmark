.text
.globl mm3
.type mm3, @function
mm3:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    # After 6 pushes, original stack args shifted by 48
    # Original entry: 8(%rsp)=A, 16(%rsp)=B, 24(%rsp)=F, 32(%rsp)=C, 40(%rsp)=D, 48(%rsp)=G
    # Now: 56(%rsp)=A, 64(%rsp)=B, 72(%rsp)=F, 80(%rsp)=C, 88(%rsp)=D, 96(%rsp)=G
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    
    # === Compute E = A * B ===
    # E is ni x nj, A is ni x nk, B is nk x nj
    mov     56(%rsp), %r10      # A
    mov     64(%rsp), %r12      # B (base for reset)
    mov     %r10, %r14          # r14 = A row pointer
    mov     %r9, %r13           # r13 = E row pointer
    mov     $0, %rbx            # row index i
    
.L_e_row:
    cmp     %rdi, %rbx
    jge     .L_e_done
    
    # Zero E[i]
    mov     %rsi, %rax
    lea     (%r13), %r11
    vpxor   %ymm0, %ymm0, %ymm0
.L_e_zero_v:
    cmp     $4, %rax
    jl      .L_e_zero_s
    vmovups %ymm0, (%r11)
    add     $32, %r11
    sub     $4, %rax
    jmp     .L_e_zero_v
.L_e_zero_s:
    jz      .L_e_zero_done
    vmovsd  %xmm0, (%r11)
    add     $8, %r11
    dec     %rax
    jmp     .L_e_zero_s
.L_e_zero_done:
    
    # K loop for row i of E
    mov     $0, %rbp
    mov     %r12, %r15          # r15 = B[k] row pointer
.L_e_k:
    cmp     %rdx, %rbp
    jge     .L_e_row_done
    
    # Load A[i][k] and broadcast
    movsd   (%r14, %rbp, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    
    # J vector loop
    mov     %rsi, %rax
    and     $-4, %rax           # rax = nj & ~3 (vector count)
    mov     $0, %r11            # j byte offset
.L_e_jv:
    cmp     %rax, %r11
    jge     .L_e_js
    vmovupd (%r15, %r11), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r13, %r11), %ymm1, %ymm1
    vmovupd %ymm1, (%r13, %r11)
    add     $32, %r11
    jmp     .L_e_jv
.L_e_js:
    # Scalar tail
    mov     %rsi, %rax
    sal     $3, %rax            # rax = nj*8
.L_e_js_loop:
    cmp     %rax, %r11
    jge     .L_e_k_done
    movsd   (%r15, %r11), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%r13, %r11), %xmm1
    movsd   %xmm1, (%r13, %r11)
    add     $8, %r11
    jmp     .L_e_js_loop
.L_e_k_done:
    inc     %rbp
    mov     %rsi, %rax
    sal     $3, %rax
    add     %rax, %r15
    jmp     .L_e_k
.L_e_row_done:
    inc     %rbx
    mov     %rsi, %rax
    sal     $3, %rax
    add     %rax, %r13
    mov     %rdx, %rax
    sal     $3, %rax
    add     %rax, %r14
    jmp     .L_e_row
.L_e_done:
    
    # === Compute F = C * D ===
    # F is nj x nl, C is nj x nm, D is nm x nl
    mov     80(%rsp), %r10      # C
    mov     88(%rsp), %r12      # D (base for reset)
    mov     72(%rsp), %r13      # F
    mov     %r10, %r14
    mov     $0, %rbx
    
.L_f_row:
    cmp     %rsi, %rbx
    jge     .L_f_done
    
    # Zero F[i]
    mov     %rcx, %rax
    lea     (%r13), %r11
    vpxor   %ymm0, %ymm0, %ymm0
.L_f_zero_v:
    cmp     $4, %rax
    jl      .L_f_zero_s
    vmovups %ymm0, (%r11)
    add     $32, %r11
    sub     $4, %rax
    jmp     .L_f_zero_v
.L_f_zero_s:
    jz      .L_f_zero_done
    vmovsd  %xmm0, (%r11)
    add     $8, %r11
    dec     %rax
    jmp     .L_f_zero_s
.L_f_zero_done:
    
    mov     $0, %rbp
    mov     %r12, %r15
.L_f_k:
    cmp     %r8, %rbp
    jge     .L_f_row_done
    
    movsd   (%r14, %rbp, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    
    mov     %rcx, %rax
    and     $-4, %rax
    mov     $0, %r11
.L_f_jv:
    cmp     %rax, %r11
    jge     .L_f_js
    vmovupd (%r15, %r11), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r13, %r11), %ymm1, %ymm1
    vmovupd %ymm1, (%r13, %r11)
    add     $32, %r11
    jmp     .L_f_jv
.L_f_js:
    mov     %rcx, %rax
    sal     $3, %rax
.L_f_js_loop:
    cmp     %rax, %r11
    jge     .L_f_k_done
    movsd   (%r15, %r11), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%r13, %r11), %xmm1
    movsd   %xmm1, (%r13, %r11)
    add     $8, %r11
    jmp     .L_f_js_loop
.L_f_k_done:
    inc     %rbp
    mov     %rcx, %rax
    sal     $3, %rax
    add     %rax, %r15
    jmp     .L_f_k
.L_f_row_done:
    inc     %rbx
    mov     %rcx, %rax
    sal     $3, %rax
    add     %rax, %r13
    mov     %r8, %rax
    sal     $3, %rax
    add     %rax, %r14
    jmp     .L_f_row
.L_f_done:
    
    # === Compute G = E * F ===
    # G is ni x nl, E is ni x nj, F is nj x nl
    mov     48(%rsp), %r10      # E (reload, r9 was overwritten? No, r9=E still, but let's use r10)
    # Actually r9 still holds E from entry. Let me use r9 for E.
    # G is at 96(%rsp)
    mov     96(%rsp), %r12      # G base... wait, I need G as output row pointer
    # Let me reorganize: r13 = G row, r14 = E row, r15 = F row
    mov     72(%rsp), %r12      # F (base for reset)
    mov     %r9, %r14           # E row pointer
    mov     96(%rsp), %r13      # G row pointer
    mov     $0, %rbx
    
.L_g_row:
    cmp     %rdi, %rbx
    jge     .L_g_done
    
    # Zero G[i]
    mov     %rcx, %rax
    lea     (%r13), %r11
    vpxor   %ymm0, %ymm0, %ymm0
.L_g_zero_v:
    cmp     $4, %rax
    jl      .L_g_zero_s
    vmovups %ymm0, (%r11)
    add     $32, %r11
    sub     $4, %rax
    jmp     .L_g_zero_v
.L_g_zero_s:
    jz      .L_g_zero_done
    vmovsd  %xmm0, (%r11)
    add     $8, %r11
    dec     %rax
    jmp     .L_g_zero_s
.L_g_zero_done:
    
    mov     $0, %rbp
    mov     %r12, %r15          # F[k] row pointer
.L_g_k:
    cmp     %rsi, %rbp
    jge     .L_g_row_done
    
    movsd   (%r14, %rbp, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    
    mov     %rcx, %rax
    and     $-4, %rax
    mov     $0, %r11
.L_g_jv:
    cmp     %rax, %r11
    jge     .L_g_js
    vmovupd (%r15, %r11), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r13, %r11), %ymm1, %ymm1
    vmovupd %ymm1, (%r13, %r11)
    add     $32, %r11
    jmp     .L_g_jv
.L_g_js:
    mov     %rcx, %rax
    sal     $3, %rax
.L_g_js_loop:
    cmp     %rax, %r11
    jge     .L_g_k_done
    movsd   (%r15, %r11), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%r13, %r11), %xmm1
    movsd   %xmm1, (%r13, %r11)
    add     $8, %r11
    jmp     .L_g_js_loop
.L_g_k_done:
    inc     %rbp
    mov     %rcx, %rax
    sal     $3, %rax
    add     %rax, %r15
    jmp     .L_g_k
.L_g_row_done:
    inc     %rbx
    mov     %rcx, %rax
    sal     $3, %rax
    add     %rax, %r13
    mov     %rsi, %rax
    sal     $3, %rax
    add     %rax, %r14
    jmp     .L_g_row
.L_g_done:
    
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size mm3, .-mm3
