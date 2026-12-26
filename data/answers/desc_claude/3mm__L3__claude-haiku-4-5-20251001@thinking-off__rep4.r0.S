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
# rax = A (from stack)
# rbx = B (from stack)
# r10 = F (from stack)
# r11 = C (from stack)
# r12 = D (from stack)
# r13 = G (from stack)

mm3:
    push %rbx
    push %r12
    push %r13
    
    # Load arguments from stack
    mov 32(%rsp), %rax      # A
    mov 40(%rsp), %rbx      # B
    mov 48(%rsp), %r10      # F
    mov 56(%rsp), %r11      # C
    mov 64(%rsp), %r12      # D
    mov 72(%rsp), %r13      # G
    
    # First: compute E = A * B (ni x nk) * (nk x nj) = (ni x nj)
    # Second: compute F = C * D (nj x nm) * (nm x nl) = (nj x nl)
    # Third: compute G = E * F (ni x nj) * (nj x nl) = (ni x nl)
    
    # E = A * B
    call matrix_mult_E
    
    # F = C * D
    call matrix_mult_F
    
    # G = E * F
    call matrix_mult_G
    
    pop %r13
    pop %r12
    pop %rbx
    ret

# Multiply A (ni x nk) * B (nk x nj) -> E (ni x nj)
# rdi=ni, rsi=nj, rdx=nk, r9=E, rax=A, rbx=B
matrix_mult_E:
    push %r14
    push %r15
    
    xor %r14, %r14          # i = 0
.loop_e_i:
    cmp %r14, %rdi
    jle .done_e
    
    xor %r15, %r15          # j = 0
.loop_e_j:
    cmp %r15, %rsi
    jle .next_e_i
    
    # Compute E[i][j] = sum(A[i][k] * B[k][j] for k in 0..nk)
    pxor %xmm0, %xmm0       # sum = 0
    xor %r10, %r10          # k = 0
    
.loop_e_k:
    cmp %r10, %rdx
    jle .store_e
    
    # A[i][k] at A + (i*nk + k)*8
    mov %r14, %r11
    imul %rdx, %r11
    add %r10, %r11
    shl $3, %r11
    movsd (%rax, %r11), %xmm1
    
    # B[k][j] at B + (k*nj + j)*8
    mov %r10, %r12
    imul %rsi, %r12
    add %r15, %r12
    shl $3, %r12
    movsd (%rbx, %r12), %xmm2
    
    # sum += A[i][k] * B[k][j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r10
    jmp .loop_e_k
    
.store_e:
    # E[i][j] at E + (i*nj + j)*8
    mov %r14, %r11
    imul %rsi, %r11
    add %r15, %r11
    shl $3, %r11
    movsd %xmm0, (%r9, %r11)
    
    inc %r15
    jmp .loop_e_j
    
.next_e_i:
    inc %r14
    jmp .loop_e_i
    
.done_e:
    pop %r15
    pop %r14
    ret

# Multiply C (nj x nm) * D (nm x nl) -> F (nj x nl)
# rdi=ni, rsi=nj, rcx=nl, r8=nm, r10=F, r11=C, r12=D
matrix_mult_F:
    push %r14
    push %r15
    
    xor %r14, %r14          # i = 0
.loop_f_i:
    cmp %r14, %rsi
    jle .done_f
    
    xor %r15, %r15          # j = 0
.loop_f_j:
    cmp %r15, %rcx
    jle .next_f_i
    
    # Compute F[i][j] = sum(C[i][k] * D[k][j] for k in 0..nm)
    pxor %xmm0, %xmm0       # sum = 0
    xor %rbx, %rbx          # k = 0
    
.loop_f_k:
    cmp %rbx, %r8
    jle .store_f
    
    # C[i][k] at C + (i*nm + k)*8
    mov %r14, %r11
    imul %r8, %r11
    add %rbx, %r11
    shl $3, %r11
    movsd (%r11, %r11), %xmm1
    
    # D[k][j] at D + (k*nl + j)*8
    mov %rbx, %r12
    imul %rcx, %r12
    add %r15, %r12
    shl $3, %r12
    movsd (%r12, %r12), %xmm2
    
    # sum += C[i][k] * D[k][j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rbx
    jmp .loop_f_k
    
.store_f:
    # F[i][j] at F + (i*nl + j)*8
    mov %r14, %r11
    imul %rcx, %r11
    add %r15, %r11
    shl $3, %r11
    movsd %xmm0, (%r10, %r11)
    
    inc %r15
    jmp .loop_f_j
    
.next_f_i:
    inc %r14
    jmp .loop_f_i
    
.done_f:
    pop %r15
    pop %r14
    ret

# Multiply E (ni x nj) * F (nj x nl) -> G (ni x nl)
# rdi=ni, rsi=nj, rcx=nl, r9=E, r10=F, r13=G
matrix_mult_G:
    push %r14
    push %r15
    
    xor %r14, %r14          # i = 0
.loop_g_i:
    cmp %r14, %rdi
    jle .done_g
    
    xor %r15, %r15          # j = 0
.loop_g_j:
    cmp %r15, %rcx
    jle .next_g_i
    
    # Compute G[i][j] = sum(E[i][k] * F[k][j] for k in 0..nj)
    pxor %xmm0, %xmm0       # sum = 0
    xor %rbx, %rbx          # k = 0
    
.loop_g_k:
    cmp %rbx, %rsi
    jle .store_g
    
    # E[i][k] at E + (i*nj + k)*8
    mov %r14, %r11
    imul %rsi, %r11
    add %rbx, %r11
    shl $3, %r11
    movsd (%r9, %r11), %xmm1
    
    # F[k][j] at F + (k*nl + j)*8
    mov %rbx, %r12
    imul %rcx, %r12
    add %r15, %r12
    shl $3, %r12
    movsd (%r10, %r12), %xmm2
    
    # sum += E[i][k] * F[k][j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rbx
    jmp .loop_g_k
    
.store_g:
    # G[i][j] at G + (i*nl + j)*8
    mov %r14, %r11
    imul %rcx, %r11
    add %r15, %r11
    shl $3, %r11
    movsd %xmm0, (%r13, %r11)
    
    inc %r15
    jmp .loop_g_j
    
.next_g_i:
    inc %r14
    jmp .loop_g_i
    
.done_g:
    pop %r15
    pop %r14
    ret
