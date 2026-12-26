    .text
    .globl mm2
    .type mm2, @function

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, 
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# SysV AMD64 calling convention:
#   rdi  = ni
#   rsi  = nj
#   rdx  = nk
#   rcx  = nl
#   xmm0 = alpha
#   xmm1 = beta
#   r8   = tmp
#   r9   = A
#   [rsp+8]  = B
#   [rsp+16] = C
#   [rsp+24] = D

mm2:
    # Prologue: save callee-saved registers
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %r10
    push    %r11
    sub     $0x10, %rsp          # 16 bytes for alpha and beta

    # Save arguments into callee-saved registers
    mov     %r8,   %rbx          # rbx = tmp
    mov     %r9,   %r12          # r12 = A
    mov     %rdx,  %r13          # r13 = nk
    mov     %rcx,  %r14          # r14 = nl
    mov     %rdi,  %r15          # r15 = ni
    mov     %rsi,  %r10          # r10 = nj
    mov     8(%rbp),  %r11       # r11 = B
    mov     16(%rbp), %rdx       # rdx = C
    mov     24(%rbp), %rcx       # rcx = D

    # Save alpha and beta on stack
    movsd   %xmm0, 0(%rsp)       # alpha
    movsd   %xmm1, 8(%rsp)       # beta

    # Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    xor     %r8, %r8             # i = 0
.Lp1_i:
    cmp     %r15, %r8            # i < ni?
    jge     .Lp1_done
    
    xor     %r9, %r9             # j = 0
.Lp1_j:
    cmp     %r10, %r9            # j < nj?
    jge     .Lp1_next_i
    
    # Initialize tmp[i*nj+j] = 0
    mov     %r8, %rax
    imul    %r10, %rax           # rax = i * nj
    add     %r9, %rax            # rax = i * nj + j
    xorps   %xmm0, %xmm0
    movsd   %xmm0, (%rbx, %rax, 8)
    
    # k loop
    xor     %rsi, %rsi           # k = 0
.Lp1_k:
    cmp     %r13, %rsi           # k < nk?
    jge     .Lp1_end_k
    
    # A[i*nk + k]
    mov     %r8, %rax
    imul    %r13, %rax           # rax = i * nk
    add     %rsi, %rax           # rax = i * nk + k
    movsd   (%r12, %rax, 8), %xmm2   # xmm2 = A[i*nk+k]
    
    # B[k*nj + j]
    mov     %rsi, %rax
    imul    %r10, %rax           # rax = k * nj
    add     %r9, %rax            # rax = k * nj + j
    movsd   (%r11, %rax, 8), %xmm3   # xmm3 = B[k*nj+j]
    
    # tmp[i*nj+j] += alpha * A * B
    mulsd   %xmm2, %xmm3         # xmm3 = A * B
    mulsd   0(%rsp), %xmm3       # xmm3 = alpha * A * B
    
    mov     %r8, %rax
    imul    %r10, %rax           # rax = i * nj
    add     %r9, %rax            # rax = i * nj + j
    addsd   (%rbx, %rax, 8), %xmm3
    movsd   %xmm3, (%rbx, %rax, 8)
    
    inc     %rsi
    jmp     .Lp1_k
.Lp1_end_k:
    
    inc     %r9
    jmp     .Lp1_j
.Lp1_next_i:
    inc     %r8
    jmp     .Lp1_i
.Lp1_done:
    
    # Phase 2: D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
    xor     %r8, %r8             # i = 0
.Lp2_i:
    cmp     %r15, %r8            # i < ni?
    jge     .Lp2_done
    
    xor     %r9, %r9             # j = 0
.Lp2_j:
    cmp     %r14, %r9            # j < nl?
    jge     .Lp2_next_i
    
    # D[i*nl+j] *= beta
    mov     %r8, %rax
    imul    %r14, %rax           # rax = i * nl
    add     %r9, %rax            # rax = i * nl + j
    movsd   (%rcx, %rax, 8), %xmm0   # xmm0 = D[i*nl+j]
    mulsd   8(%rsp), %xmm0       # xmm0 *= beta
    movsd   %xmm0, (%rcx, %rax, 8)
    
    # k loop
    xor     %rsi, %rsi           # k = 0
.Lp2_k:
    cmp     %r10, %rsi           # k < nj?
    jge     .Lp2_end_k
    
    # tmp[i*nj + k]
    mov     %r8, %rax
    imul    %r10, %rax           # rax = i * nj
    add     %rsi, %rax           # rax = i * nj + k
    movsd   (%rbx, %rax, 8), %xmm2   # xmm2 = tmp[i*nj+k]
    
    # C[k*nl + j]
    mov     %rsi, %rax
    imul    %r14, %rax           # rax = k * nl
    add     %r9, %rax            # rax = k * nl + j
    movsd   (%rdx, %rax, 8), %xmm3   # xmm3 = C[k*nl+j]
    
    # D[i*nl+j] += tmp * C
    mulsd   %xmm2, %xmm3         # xmm3 = tmp * C
    
    mov     %r8, %rax
    imul    %r14, %rax           # rax = i * nl
    add     %r9, %rax            # rax = i * nl + j
    addsd   (%rcx, %rax, 8), %xmm3
    movsd   %xmm3, (%rcx, %rax, 8)
    
    inc     %rsi
    jmp     .Lp2_k
.Lp2_end_k:
    
    inc     %r9
    jmp     .Lp2_j
.Lp2_next_i:
    inc     %r8
    jmp     .Lp2_i
.Lp2_done:
    
    # Epilogue
    add     $0x10, %rsp
    pop     %r11
    pop     %r10
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size mm2, .-mm2
