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
    
    # Stack layout after 6 pushes (48 bytes):
    # 56(%rsp)=A, 64(%rsp)=B, 72(%rsp)=F, 80(%rsp)=C, 88(%rsp)=D, 96(%rsp)=G
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    
    # === Compute E = A * B ===
    # E (ni x nj) = A (ni x nk) * B (nk x nj)
    # p=ni, r=nk, q=nj
    mov     56(%rsp), %r14      # r14 = A base (row i of Y)
    mov     64(%rsp), %r12      # r12 = B base (Z)
    mov     %r9, %r13           # r13 = E base (X)
    xor     %rbx, %rbx          # row i = 0
    
.L_e_row:
    cmp     %rdi, %rbx          # i < ni?
    jge     .L_e_done
    
    # Zero out E[i][0..nj-1]
    mov     %rsi, %rax          # rax = nj
    mov     %r13, %r11          # r11 = &E[i]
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
    
    # K loop: k = 0..nk-1
    xor     %rbp, %rbp          # k = 0
    mov     %r12, %r15          # r15 = B[k] pointer
.L_e_k:
    cmp     %rdx, %rbp          # k < nk?
    jge     .L_e_row_done
    
    # broadcast A[i][k]
    movsd   (%r14, %rbp, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    
    # J vector loop: j = 0..(nj & ~3)-1 step 4
    mov     %rsi, %rax
    and     $-4, %rax           # rax = nj & ~3
    xor     %r11, %r11          # j byte offset = 0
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
    # J scalar tail: j from (nj & ~3) to nj-1
    mov     %rsi, %rax
    sal     $3, %rax            # rax = nj * 8 (total bytes)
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
    # advance r15 by nj*8 bytes
    mov     %rsi, %rax
    sal     $3, %rax
    add     %rax, %r15
    jmp     .L_e_k
.L_e_row_done:
    inc     %rbx
    # advance r13 (E) by nj*8, r14 (A) by nk*8
    mov     %rsi, %rax
    sal     $3, %rax
    add     %rax, %r13
    mov     %rdx, %rax
    sal     $3, %rax
    add     %rax, %r14
    jmp     .L_e_row
.L_e_done:
    
    # === Compute F = C * D ===
    # F (nj x nl) = C (nj x nm) * D (nm x nl)
    # p=nj, r=nm, q=nl
    mov     80(%rsp), %r14      # r14 = C base (row i of Y)
    mov     88(%rsp), %r12      # r12 = D base (Z)
    mov     72(%rsp), %r13      # r13 = F base (X)
    xor     %rbx, %rbx          # row i = 0
    
.L_f_row:
    cmp     %rsi, %rbx          # i < nj?
    jge     .L_f_done
    
    # Zero out F[i][0..nl-1]
    mov     %rcx, %rax          # rax = nl
    mov     %r13, %r11          # r11 = &F[i]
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
    
    # K loop: k = 0..nm-1
    xor     %rbp, %rbp          # k = 0
    mov     %r12, %r15          # r15 = D[k] pointer
.L_f_k:
    cmp     %r8, %rbp           # k < nm?
    jge     .L_f_row_done
    
    # broadcast C[i][k]
    movsd   (%r14, %rbp, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    
    # J vector loop: j = 0..(nl & ~3)-1 step 4
    mov     %rcx, %rax
    and     $-4, %rax           # rax = nl & ~3
    xor     %r11, %r11          # j byte offset = 0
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
    # J scalar tail: j from (nl & ~3) to nl-1
    mov     %rcx, %rax
    sal     $3, %rax            # rax = nl * 8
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
    # advance r15 by nl*8 bytes
    mov     %rcx, %rax
    sal     $3, %rax
    add     %rax, %r15
    jmp     .L_f_k
.L_f_row_done:
    inc     %rbx
    # advance r13 (F) by nl*8, r14 (C) by nm*8
    mov     %rcx, %rax
    sal     $3, %rax
    add     %rax, %r13
    mov     %r8, %rax
    sal     $3, %rax
    add     %rax, %r14
    jmp     .L_f_row
.L_f_done:
    
    # === Compute G = E * F ===
    # G (ni x nl) = E (ni x nj) * F (nj x nl)
    # p=ni, r=nj, q=nl
    mov     %r9, %r14           # r14 = E base (row i of Y)
    mov     72(%rsp), %r12      # r12 = F base (Z)
    mov     96(%rsp), %r13      # r13 = G base (X)
    xor     %rbx, %rbx          # row i = 0
    
.L_g_row:
    cmp     %rdi, %rbx          # i < ni?
    jge     .L_g_done
    
    # Zero out G[i][0..nl-1]
    mov     %rcx, %rax          # rax = nl
    mov     %r13, %r11          # r11 = &G[i]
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
    
    # K loop: k = 0..nj-1
    xor     %rbp, %rbp          # k = 0
    mov     %r12, %r15          # r15 = F[k] pointer
.L_g_k:
    cmp     %rsi, %rbp          # k < nj?
    jge     .L_g_row_done
    
    # broadcast E[i][k]
    movsd   (%r14, %rbp, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    
    # J vector loop: j = 0..(nl & ~3)-1 step 4
    mov     %rcx, %rax
    and     $-4, %rax           # rax = nl & ~3
    xor     %r11, %r11          # j byte offset = 0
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
    # J scalar tail: j from (nl & ~3) to nl-1
    mov     %rcx, %rax
    sal     $3, %rax            # rax = nl * 8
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
    # advance r15 by nl*8 bytes
    mov     %rcx, %rax
    sal     $3, %rax
    add     %rax, %r15
    jmp     .L_g_k
.L_g_row_done:
    inc     %rbx
    # advance r13 (G) by nl*8, r14 (E) by nj*8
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
