.global mm3
.text
.align 16

# void mm3(long ni, long nj, long nk, long nl, long nm, double *E, const double *A, const double *B, double *F, const double *C, const double *D, double *G)
# rdi = ni
# rsi = nj
# rdx = nk
# rcx = nl
# r8  = nm
# r9  = E
# stack: A, B, F, C, D, G

mm3:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Load arguments from stack (5 regs pushed = 40 bytes)
    mov 40(%rsp), %rax      # A
    mov 48(%rsp), %rbx      # B
    mov 56(%rsp), %r10      # F
    mov 64(%rsp), %r11      # C
    mov 72(%rsp), %r12      # D
    mov 80(%rsp), %r13      # G
    
    # Save original values we'll need
    mov %rdi, %r14          # ni
    mov %rsi, %r15          # nj
    
    # First: compute E = A * B (ni x nk) * (nk x nj) = (ni x nj)
    # Loop: for i in 0..ni, for j in 0..nj
    #   E[i,j] = sum over k in 0..nk of A[i,k] * B[k,j]
    
    xor %rbx, %rbx          # i = 0
.loop_ab_i:
    cmp %rbx, %r14
    jge .done_ab
    
    xor %r12, %r12          # j = 0
.loop_ab_j:
    cmp %r12, %r15
    jge .next_ab_i
    
    pxor %xmm0, %xmm0       # sum = 0
    xor %r13, %r13          # k = 0
    
.loop_ab_k:
    cmp %r13, %rdx
    jge .store_ab
    
    # A[i][k] at A + (i*nk + k)*8
    mov %rbx, %r11
    imul %rdx, %r11
    add %r13, %r11
    shl $3, %r11
    movsd (%rax, %r11), %xmm1
    
    # B[k][j] at B + (k*nj + j)*8
    mov %r13, %r10
    imul %r15, %r10
    add %r12, %r10
    shl $3, %r10
    movsd (%rbx, %r10), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r13
    jmp .loop_ab_k
    
.store_ab:
    # E[i][j] at E + (i*nj + j)*8
    mov %rbx, %r11
    imul %r15, %r11
    add %r12, %r11
    shl $3, %r11
    movsd %xmm0, (%r9, %r11)
    
    inc %r12
    jmp .loop_ab_j
    
.next_ab_i:
    inc %rbx
    jmp .loop_ab_i
    
.done_ab:
    # Reload from stack for second multiplication
    mov 64(%rsp), %r11      # C
    mov 72(%rsp), %r12      # D
    mov 56(%rsp), %r10      # F
    
    # Second: compute F = C * D (nj x nm) * (nm x nl) = (nj x nl)
    # Loop: for i in 0..nj, for j in 0..nl
    #   F[i,j] = sum over k in 0..nm of C[i,k] * D[k,j]
    
    xor %rbx, %rbx          # i = 0
.loop_cd_i:
    cmp %rbx, %r15          # nj
    jge .done_cd
    
    xor %r13, %r13          # j = 0
.loop_cd_j:
    cmp %r13, %rcx          # nl
    jge .next_cd_i
    
    pxor %xmm0, %xmm0       # sum = 0
    xor %r14, %r14          # k = 0
    
.loop_cd_k:
    cmp %r14, %r8           # nm
    jge .store_cd
    
    # C[i][k] at C + (i*nm + k)*8
    mov %rbx, %r10
    imul %r8, %r10
    add %r14, %r10
    shl $3, %r10
    movsd (%r11, %r10), %xmm1
    
    # D[k][j] at D + (k*nl + j)*8
    mov %r14, %r10
    imul %rcx, %r10
    add %r13, %r10
    shl $3, %r10
    movsd (%r12, %r10), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r14
    jmp .loop_cd_k
    
.store_cd:
    # F[i][j] at F + (i*nl + j)*8
    mov %rbx, %r10
    imul %rcx, %r10
    add %r13, %r10
    shl $3, %r10
    movsd %xmm0, (%r10, %r10)
    
    inc %r13
    jmp .loop_cd_j
    
.next_cd_i:
    inc %rbx
    jmp .loop_cd_i
    
.done_cd:
    # Reload for third multiplication
    mov 40(%rsp), %r14      # A (reuse for ni)
    mov 56(%rsp), %r10      # F
    mov 80(%rsp), %r13      # G
    
    # Third: compute G = E * F (ni x nj) * (nj x nl) = (ni x nl)
    
    xor %rbx, %rbx          # i = 0
.loop_ef_i:
    cmp %rbx, %rdi          # ni
    jge .done_ef
    
    xor %r12, %r12          # j = 0
.loop_ef_j:
    cmp %r12, %rcx          # nl
    jge .next_ef_i
    
    pxor %xmm0, %xmm0       # sum = 0
    xor %r14, %r14          # k = 0
    
.loop_ef_k:
    cmp %r14, %r15          # nj
    jge .store_ef
    
    # E[i][k] at E + (i*nj + k)*8
    mov %rbx, %r11
    imul %r15, %r11
    add %r14, %r11
    shl $3, %r11
    movsd (%r9, %r11), %xmm1
    
    # F[k][j] at F + (k*nl + j)*8
    mov %r14, %r11
    imul %rcx, %r11
    add %r12, %r11
    shl $3, %r11
    movsd (%r10, %r11), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r14
    jmp .loop_ef_k
    
.store_ef:
    # G[i][j] at G + (i*nl + j)*8
    mov %rbx, %r11
    imul %rcx, %r11
    add %r12, %r11
    shl $3, %r11
    movsd %xmm0, (%r13, %r11)
    
    inc %r12
    jmp .loop_ef_j
    
.next_ef_i:
    inc %rbx
    jmp .loop_ef_i
    
.done_ef:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
