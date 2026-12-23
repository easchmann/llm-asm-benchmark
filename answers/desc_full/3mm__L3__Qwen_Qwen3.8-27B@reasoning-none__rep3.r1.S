.text
.globl mm3
.type mm3, @function

# void mm3(long ni, long nj, long nk, long nl, long nm, double *E, const double *A, const double *B, double *F, const double *C, const double *D, double *G)
#
# System V calling convention for x86-64:
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   rcx = nl
#   r8  = nm
#   r9  = E
#   stack: A, B, F, C, D, G

mm3:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $32, %rsp        # local space for sizes

    # Save sizes to local variables
    # At entry: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    mov     %rdi, (%rsp)     # ni
    mov     %rsi, 8(%rsp)    # nj
    mov     %rdx, 16(%rsp)   # nk
    mov     %rcx, 24(%rsp)   # nl
    # nm is in r8, save it too (but we have only 32 bytes, let's add more)
    # Actually I need 5 sizes: ni, nj, nk, nl, nm
    # Let me use 40 bytes
    # Redo: sub $40, %rsp
    # But I already did sub $32. Let me adjust.
    # Actually let me just use 40 bytes from the start. Let me fix the sub.
    
    # Hmm, I already committed to sub $32. Let me just use r8 for nm and not store it.
    # Or store nm in a register. Let me use r15 for nm.
    mov     %r8, %r15        # r15 = nm
    
    # Load pointers from stack
    # After push %rbp: [rbp+8]=A, [rbp+16]=B, [rbp+24]=F, [rbp+32]=C, [rbp+40]=D, [rbp+48]=G
    mov     8(%rbp), %rbx     # rbx = A
    mov     16(%rbp), %r11    # r11 = B
    mov     24(%rbp), %r12    # r12 = F
    mov     32(%rbp), %rsi    # rsi = C (rsi was nj, but we saved nj to stack)
    mov     40(%rbp), %rdi    # rdi = D (rdi was ni, but we saved ni to stack)
    mov     48(%rbp), %r10    # r10 = G
    # r9 = E (unchanged)
    # r12 = F
    # r15 = nm
    
    # Sizes:
    #   ni = (%rsp)
    #   nj = 8(%rsp)
    #   nk = 16(%rsp)
    #   nl = 24(%rsp)
    #   nm = r15
    #
    # Pointers:
    #   rbx = A, r11 = B, r9 = E, r12 = F, rsi = C, rdi = D, r10 = G
    #
    # Available temp registers: rax, rcx, rdx, r8, r13, r14
    
    # === First matrix multiply: E = A * B ===
    # A: ni x nk, B: nk x nj, E: ni x nj
    # E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    
    mov     $0, %rax          # i = 0
.L1_i:
    mov     (%rsp), %rcx
    cmp     %rcx, %rax
    jge     .L1_done_i
    
    mov     $0, %rdx          # j = 0
.L1_j:
    mov     8(%rsp), %rcx
    cmp     %rcx, %rdx
    jge     .L1_done_j
    
    # Compute A row base: A + i*nk
    mov     16(%rsp), %r8
    imul    %rax, %r8
    lea     (%rbx,%r8), %r13  # r13 = A + i*nk
    
    xorpd   %xmm0, %xmm0      # acc = 0
    mov     $0, %r8           # k = 0
.L1_k:
    mov     16(%rsp), %rcx
    cmp     %rcx, %r8
    jge     .L1_done_k
    
    # A[i][k] at r13 + k*8
    # B[k][j] at B + k*nj + j
    # nj = 8(%rsp)
    mov     8(%rsp), %rcx
    imul    %r8, %rcx
    lea     (%r11,%rcx), %r14  # r14 = B + k*nj
    lea     (%r14,%rdx,8), %r14  # r14 = B + k*nj + j
    lea     (%r13,%r8,8), %r13  # r13 = A + i*nk + k (temp)
    
    movsd   (%r13), %xmm1
    movsd   (%r14), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    inc     %r8
    jmp     .L1_k
.L1_done_k:
    # Restore r13 (it was clobbered in the loop)
    mov     16(%rsp), %r8
    imul    %rax, %r8
    lea     (%rbx,%r8), %r13  # r13 = A + i*nk again (we'll recompute E addr)
    
    # Store E[i][j]
    # E[i][j] = E + i*nj + j
    mov     8(%rsp), %r8
    imul    %rax, %r8
    lea     (%r9,%r8), %r13
    lea     (%r13,%rdx,8), %r13
    movsd   %xmm0, (%r13)
    
    inc     %rdx
    jmp     .L1_j
.L1_done_j:
    inc     %rax
    jmp     .L1_i
.L1_done_i:
    
    # === Second matrix multiply: F = C * D ===
    # C: nj x nm, D: nm x nl, F: nj x nl
    # F[j][l] = sum_{m=0}^{nm-1} C[j][m] * D[m][l]
    
    mov     $0, %rax          # j = 0
.L2_j:
    mov     8(%rsp), %rcx
    cmp     %rcx, %rax
    jge     .L2_done_j
    
    mov     $0, %rdx          # l = 0
.L2_l:
    mov     24(%rsp), %rcx
    cmp     %rcx, %rdx
    jge     .L2_done_l
    
    # Compute C row base: C + j*nm
    imul    %rax, %r15, %r8   # r8 = j*nm (using r15 as nm)
    # Wait, imul with three operands: r8 = rax * r15
    # But r15 is nm. Yes.
    # Actually: imul %rax, %r15, %r8 means r8 = rax * r15. Good.
    # But I already have r8. Let me use r13.
    # Redo:
    
    # Let me be more careful. I'll use r13 for temporary computations.
    
    # C row base:
    mov     %r15, %r8
    imul    %rax, %r8
    lea     (%rsi,%r8), %r13  # r13 = C + j*nm
    
    xorpd   %xmm0, %xmm0      # acc = 0
    mov     $0, %r8           # m = 0
.L2_m:
    cmp     %r15, %r8
    jge     .L2_done_m
    
    # C[j][m] at r13 + m*8
    # D[m][l] at D + m*nl + l
    mov     24(%rsp), %rcx
    imul    %r8, %rcx
    lea     (%rdi,%rcx), %r14  # r14 = D + m*nl
    lea     (%r14,%rdx,8), %r14  # r14 = D + m*nl + l
    lea     (%r13,%r8,8), %r13  # temp: C + j*nm + m
    
    movsd   (%r13), %xmm1
    movsd   (%r14), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    inc     %r8
    jmp     .L2_m
.L2_done_m:
    # Restore r13
    mov     %r15, %r8
    imul    %rax, %r8
    lea     (%rsi,%r8), %r13  # C + j*nm
    
    # Store F[j][l] = F + j*nl + l
    mov     24(%rsp), %r8
    imul    %rax, %r8
    lea     (%r12,%r8), %r13
    lea     (%r13,%rdx,8), %r13
    movsd   %xmm0, (%r13)
    
    inc     %rdx
    jmp     .L2_l
.L2_done_l:
    inc     %rax
    jmp     .L2_j
.L2_done_j:
    
    # === Third matrix multiply: G = E * F ===
    # E: ni x nj, F: nj x nl, G: ni x nl
    # G[i][l] = sum_{j=0}^{nj-1} E[i][j] * F[j][l]
    
    mov     $0, %rax          # i = 0
.L3_i:
    mov     (%rsp), %rcx
    cmp     %rcx, %rax
    jge     .L3_done_i
    
    mov     $0, %rdx          # l = 0
.L3_l:
    mov     24(%rsp), %rcx
    cmp     %rcx, %rdx
    jge     .L3_done_l
    
    # Compute E row base: E + i*nj
    mov     8(%rsp), %r8
    imul    %rax, %r8
    lea     (%r9,%r8), %r13   # r13 = E + i*nj
    
    xorpd   %xmm0, %xmm0      # acc = 0
    mov     $0, %r8           # j = 0
.L3_j:
    mov     8(%rsp), %rcx
    cmp     %rcx, %r8
    jge     .L3_done_j
    
    # E[i][j] at r13 + j*8
    # F[j][l] at F + j*nl + l
    mov     24(%rsp), %rcx
    imul    %r8, %rcx
    lea     (%r12,%rcx), %r14  # r14 = F + j*nl
    lea     (%r14,%rdx,8), %r14  # r14 = F + j*nl + l
    lea     (%r13,%r8,8), %r13  # temp: E + i*nj + j
    
    movsd   (%r13), %xmm1
    movsd   (%r14), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    inc     %r8
    jmp     .L3_j
.L3_done_j:
    # Restore r13
    mov     8(%rsp), %r8
    imul    %rax, %r8
    lea     (%r9,%r8), %r13   # E + i*nj
    
    # Store G[i][l] = G + i*nl + l
    mov     24(%rsp), %r8
    imul    %rax, %r8
    lea     (%r10,%r8), %r13
    lea     (%r13,%rdx,8), %r13
    movsd   %xmm0, (%r13)
    
    inc     %rdx
    jmp     .L3_l
.L3_done_l:
    inc     %rax
    jmp     .L3_i
.L3_done_i:
    
    # Epilogue
    add     $32, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size mm3, .-mm3
