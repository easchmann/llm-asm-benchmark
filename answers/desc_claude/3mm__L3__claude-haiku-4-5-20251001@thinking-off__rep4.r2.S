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
    sub $8, %rsp            # Align stack to 16 bytes
    
    # Arguments from stack (after 6 pushes = 48 bytes)
    mov 48(%rsp), %r10      # A
    mov 56(%rsp), %r11      # B
    mov 64(%rsp), %r12      # F
    mov 72(%rsp), %r13      # C
    mov 80(%rsp), %r14      # D
    mov 88(%rsp), %r15      # G
    
    # Save parameters in callee-saved registers
    mov %rdi, %rbx          # ni
    # rsi = nj (callee-saved)
    # rdx = nk (callee-saved)
    # rcx = nl (callee-saved)
    # r8  = nm (callee-saved)
    # r9  = E  (callee-saved)
    
    # First: compute E = A * B (ni x nk) * (nk x nj) = (ni x nj)
    xor %r12, %r12          # i = 0
.loop_ab_i:
    cmp %r12, %rbx
    jge .done_ab
    
    xor %r13, %r13          # j = 0
.loop_ab_j:
    cmp %r13, %rsi
    jge .next_ab_i
    
    pxor %xmm0, %xmm0       # sum = 0
    xor %r14, %r14          # k = 0
    
.loop_ab_k:
    cmp %r14, %rdx
    jge .store_ab
    
    # A[i][k] at A + (i*nk + k)*8
    mov %r12, %rax
    imul %rdx, %rax
    add %r14, %rax
    shl $3, %rax
    movsd (%r10, %rax), %xmm1
    
    # B[k][j] at B + (k*nj + j)*8
    mov %r14, %rax
    imul %rsi, %rax
    add %r13, %rax
    shl $3, %rax
    movsd (%r11, %rax), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r14
    jmp .loop_ab_k
    
.store_ab:
    # E[i][j] at E + (i*nj + j)*8
    mov %r12, %rax
    imul %rsi, %rax
    add %r13, %rax
    shl $3, %rax
    movsd %xmm0, (%r9, %rax)
    
    inc %r13
    jmp .loop_ab_j
    
.next_ab_i:
    inc %r12
    jmp .loop_ab_i
    
.done_ab:
    # Second: compute F = C * D (nj x nm) * (nm x nl) = (nj x nl)
    xor %r12, %r12          # i = 0
.loop_cd_i:
    cmp %r12, %rsi          # nj
    jge .done_cd
    
    xor %r14, %r14          # j = 0
.loop_cd_j:
    cmp %r14, %rcx          # nl
    jge .next_cd_i
    
    pxor %xmm0, %xmm0       # sum = 0
    xor %r15, %r15          # k = 0
    
.loop_cd_k:
    cmp %r15, %r8           # nm
    jge .store_cd
    
    # C[i][k] at C + (i*nm + k)*8
    mov %r12, %rax
    imul %r8, %rax
    add %r15, %rax
    shl $3, %rax
    movsd (%r13, %rax), %xmm1
    
    # D[k][j] at D + (k*nl + j)*8
    mov %r15, %rax
    imul %rcx, %rax
    add %r14, %rax
    shl $3, %rax
    movsd (%r14, %rax), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r15
    jmp .loop_cd_k
    
.store_cd:
    # F[i][j] at F + (i*nl + j)*8
    mov %r12, %rax
    imul %rcx, %rax
    add %r14, %rax
    shl $3, %rax
    movsd %xmm0, (%r12, %rax)
    
    inc %r14
    jmp .loop_cd_j
    
.next_cd_i:
    inc %r12
    jmp .loop_cd_i
    
.done_cd:
    # Reload F and G pointers from stack
    mov 64(%rsp), %r12      # F
    mov 88(%rsp), %r15      # G
    
    # Third: compute G = E * F (ni x nj) * (nj x nl) = (ni x nl)
    xor %r14, %r14          # i = 0
.loop_ef_i:
    cmp %r14, %rbx          # ni
    jge .done_ef
    
    xor %r13, %r13          # j = 0
.loop_ef_j:
    cmp %r13, %rcx          # nl
    jge .next_ef_i
    
    pxor %xmm0, %xmm0       # sum = 0
    xor %r10, %r10          # k = 0
    
.loop_ef_k:
    cmp %r10, %rsi          # nj
    jge .store_ef
    
    # E[i][k] at E + (i*nj + k)*8
    mov %r14, %rax
    imul %rsi, %rax
    add %r10, %rax
    shl $3, %rax
    movsd (%r9, %rax), %xmm1
    
    # F[k][j] at F + (k*nl + j)*8
    mov %r10, %rax
    imul %rcx, %rax
    add %r13, %rax
    shl $3, %rax
    movsd (%r12, %rax), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r10
    jmp .loop_ef_k
    
.store_ef:
    # G[i][j] at G + (i*nl + j)*8
    mov %r14, %rax
    imul %rcx, %rax
    add %r13, %rax
    shl $3, %rax
    movsd %xmm0, (%r15, %rax)
    
    inc %r13
    jmp .loop_ef_j
    
.next_ef_i:
    inc %r14
    jmp .loop_ef_i
    
.done_ef:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
