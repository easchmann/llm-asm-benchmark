    .text
    .globl syrk
    .type syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# Arguments:
#   rdi = n
#   rsi = m
#   xmm0 = alpha
#   xmm1 = beta
#   rdx = C (after beta on stack)
#   rcx = A (after C on stack)
#
# Stack layout at entry:
#   rsp+8  = C
#   rsp+16 = A

syrk:
    push    rbp
    mov     rbp, rsp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    
    # Load arguments from stack
    mov     r8, [rbp+16]     # C
    mov     r9, [rbp+24]     # A
    
    # Broadcast beta to all elements of ymm1
    vbroadcastsd ymm1, xmm1
    
    # Broadcast alpha to all elements of ymm2
    vbroadcastsd ymm2, xmm0
    
    # Outer loop over i
    xor     r10, r10         # i = 0
.Louter_i:
    cmp     r10, rdi
    jge     .Ldone
    
    # Compute C_row = C + i*n
    mov     rax, r10
    imul    rax, rdi
    lea     r11, [r8 + rax*8]  # r11 = &C[i][0]
    
    # Compute A_row = A + i*m
    mov     rax, r10
    imul    rax, rsi
    lea     r12, [r9 + rax*8]  # r12 = &A[i][0]
    
    # Inner loop j = 0 to i
    xor     r13, r13         # j = 0
    lea     r14, [r11 + r13*8] # pointer to current C element
    
.Linner_j:
    cmp     r13, r10
    jg      .Ldone_inner_j
    
    # C[i][j] *= beta
    vmovsd  xmm3, [r11 + r13*8]
    vmulsd  xmm3, xmm3, xmm1
    vmovsd  [r11 + r13*8], xmm3
    
    inc     r13
    cmp     r13, r10
    jle     .Linner_j
    
.Ldone_inner_j:
    
    # Now k loop
    xor     r15, r15         # k = 0
.Lloop_k:
    cmp     r15, rsi
    jge     .Lnext_i
    
    # Load A[i][k]
    mov     rax, r15
    vmovsd  xmm4, [r12 + rax*8]  # xmm4 = A[i][k]
    vbroadcastsd ymm4, xmm4       # broadcast for j loop
    
    # Load A[0][k], A[1][k], ... up to A[i][k]
    # For each j in 0..i: C[i][j] += alpha * A[i][k] * A[j][k]
    xor     r13, r13         # j = 0
.Lloop_jk:
    cmp     r13, r10
    jg      .Lnext_k
    
    # Load A[j][k]
    mov     rax, r13
    imul    rax, rsi
    add     rax, r15
    vmovsd  xmm5, [r9 + rax*8]   # xmm5 = A[j][k]
    
    # Compute alpha * A[i][k] * A[j][k]
    vmulsd  xmm5, xmm5, xmm4
    vmulsd  xmm5, xmm5, xmm2
    
    # Add to C[i][j]
    vmovsd  xmm3, [r11 + r13*8]
    vaddsd  xmm3, xmm3, xmm5
    vmovsd  [r11 + r13*8], xmm3
    
    inc     r13
    jmp     .Lloop_jk
    
.Lnext_k:
    inc     r15
    jmp     .Lloop_k
    
.Lnext_i:
    inc     r10
    jmp     .Louter_i
    
.Ldone:
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret
    .size syrk, .-syrk
