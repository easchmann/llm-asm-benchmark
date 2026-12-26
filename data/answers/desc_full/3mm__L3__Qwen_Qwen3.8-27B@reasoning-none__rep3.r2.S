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
    push    %r10
    push    %r11
    
    # Allocate space for 5 sizes (40 bytes)
    sub     $40, %rsp
    
    # Save sizes
    mov     %rdi, 0(%rsp)     # ni
    mov     %rsi, 8(%rsp)     # nj
    mov     %rdx, 16(%rsp)    # nk
    mov     %rcx, 24(%rsp)    # nl
    mov     %r8,  32(%rsp)    # nm
    
    # Load pointers from stack (at function entry, [rbp+8] = A, etc.)
    mov     8(%rbp),  %rbx     # rbx = A
    mov     16(%rbp), %r11     # r11 = B
    mov     24(%rbp), %r12     # r12 = F
    mov     32(%rbp), %r13     # r13 = C
    mov     40(%rbp), %r14     # r14 = D
    mov     48(%rbp), %r15     # r15 = G
    # r9 = E

    # === Matrix multiply 1: E = A * B ===
    # E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    # A: ni x nk, B: nk x nj, E: ni x nj
    
    xorpd   %xmm0, %xmm0
    mov     $0, %rax           # i
.L1_i:
    mov     0(%rsp), %rcx      # ni
    cmp     %rax, %rcx
    jge     .L1_done_i
    
    mov     $0, %rdx           # j
.L1_j:
    mov     8(%rsp), %rcx      # nj
    cmp     %rdx, %rcx
    jge     .L1_done_j
    
    # Compute base pointers
    # A row i: A + i * nk
    mov     16(%rsp), %r8      # nk
    imul    %rax, %r8          # r8 = i * nk
    lea     (%rbx, %r8, 8), %r8  # r8 = &A[i][0]
    
    # B col j: B + k * nj + j for each k
    # Precompute j * 8 for byte offset
    mov     %rdx, %r10         # r10 = j
    shl     $3, %r10           # r10 = j * 8
    
    xorpd   %xmm1, %xmm1       # accumulator
    mov     $0, %r8            # k
    
.L1_k:
    mov     16(%rsp), %rcx     # nk
    cmp     %r8, %rcx
    jge     .L1_done_k
    
    # A[i][k] is at r8_old + k*8, but r8 is now k. Let me save the row base.
    # I need to save the A row base before using r8 for k.
    # Let me restructure: save row base in a local var or use a different reg.
    
    # Let me save the A row base pointer in a local variable
    # Actually, I should have saved it before starting the k loop.
    # Let me fix: save A row base to 40(%rsp) - but that's beyond my 40 bytes of local space.
    # I allocated 40 bytes for 5 sizes. Let me allocate more.
    
    # This approach is getting messy. Let me use a different strategy:
    # Compute A[i][k] on the fly: A + (i*nk + k)
    # and B[k][j] on the fly: B + (k*nj + j)
    
    # For now, let me just use the registers differently.
    # Save the A row base in r10 (but r10 = j*8)
    # Let me use a local variable. I need more local space.
    
    # Let me fix the allocation: use 48 bytes
    # But I already did sub $40. Let me adjust.
    
    # For now, let me just compute addresses directly.
    
    # A[i][k]: A + (i*nk + k) * 8
    # We have rax = i, r8 = k
    # Need i*nk + k, then multiply by 8
    
    # This is inefficient but correct. Let me just do it.
    
    # Actually, let me save the A row base. I'll use a scratch area.
    # Let me push/pop the row base, or just recompute.
    
    # Recompute approach:
    # A[i][k] address = A + i*nk + k (elements)
    # B[k][j] address = B + k*nj + j (elements)
    
    # Let me save i*nk in a local var. I need 6 local vars: ni,nj,nk,nl,nm, and one more.
    # Let me allocate 48 bytes.
    
    # For the k loop, let me just use simple address computation.
    
    # A[i][k]: need to compute i*nk + k
    mov     16(%rsp), %rcx     # nk
    imul    %rax, %rcx         # rcx = i*nk
    add     %r8, %rcx          # rcx = i*nk + k
    lea     (%rbx, %rcx, 8), %r10  # r10 = &A[i][k]
    
    # B[k][j]: need to compute k*nj + j
    mov     8(%rsp), %rcx      # nj
    imul    %r8, %rcx          # rcx = k*nj
    add     %rdx, %rcx         # rcx = k*nj + j
    lea     (%r11, %rcx, 8), %r13  # r13 = &B[k][j]
    
    movsd   (%r10), %xmm2
    movsd   (%r13), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    
    inc     %r8
    jmp     .L1_k
.L1_done_k:
    # Store E[i][j]
    # E[i][j] = E + i*nj + j
    mov     8(%rsp), %r8       # nj
    imul    %rax, %r8          # r8 = i*nj
    add     %rdx, %r8          # r8 = i*nj + j
    lea     (%r9, %r8, 8), %r8  # r8 = &E[i][j]
    movsd   %xmm1, (%r8)
    
    inc     %rdx
    jmp     .L1_j
.L1_done_j:
    inc     %rax
    jmp     .L1_i
.L1_done_i:
    
    # === Matrix multiply 2: F = C * D ===
    # F[j][l] = sum_{m=0}^{nm-1} C[j][m] * D[m][l]
    # C: nj x nm, D: nm x nl, F: nj x nl
    
    xorpd   %xmm0, %xmm0
    mov     $0, %rax           # j
.L2_j:
    mov     8(%rsp), %rcx      # nj
    cmp     %rax, %rcx
    jge     .L2_done_j
    
    mov     $0, %rdx           # l
.L2_l:
    mov     24(%rsp), %rcx     # nl
    cmp     %rdx, %rcx
    jge     .L2_done_l
    
    xorpd   %xmm1, %xmm1       # accumulator
    mov     $0, %r8            # m
    
.L2_m:
    mov     32(%rsp), %rcx     # nm
    cmp     %r8, %rcx
    jge     .L2_done_m
    
    # C[j][m] = C + j*nm + m
    mov     32(%rsp), %rcx     # nm
    imul    %rax, %rcx         # rcx = j*nm
    add     %r8, %rcx          # rcx = j*nm + m
    lea     (%r13, %rcx, 8), %r10  # r10 = &C[j][m]
    
    # D[m][l] = D + m*nl + l
    mov     24(%rsp), %rcx     # nl
    imul    %r8, %rcx          # rcx = m*nl
    add     %rdx, %rcx         # rcx = m*nl + l
    lea     (%r14, %rcx, 8), %r13  # r13 = &D[m][l]
    
    movsd   (%r10), %xmm2
    movsd   (%r13), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    
    inc     %r8
    jmp     .L2_m
.L2_done_m:
    # Store F[j][l]
    # F[j][l] = F + j*nl + l
    mov     24(%rsp), %r8      # nl
    imul    %rax, %r8          # r8 = j*nl
    add     %rdx, %r8          # r8 = j*nl + l
    lea     (%r12, %r8, 8), %r8  # r8 = &F[j][l]
    movsd   %xmm1, (%r8)
    
    inc     %rdx
    jmp     .L2_l
.L2_done_l:
    inc     %rax
    jmp     .L2_j
.L2_done_j:
    
    # === Matrix multiply 3: G = E * F ===
    # G[i][l] = sum_{j=0}^{nj-1} E[i][j] * F[j][l]
    # E: ni x nj, F: nj x nl, G: ni x nl
    
    xorpd   %xmm0, %xmm0
    mov     $0, %rax           # i
.L3_i:
    mov     0(%rsp), %rcx      # ni
    cmp     %rax, %rcx
    jge     .L3_done_i
    
    mov     $0, %rdx           # l
.L3_l:
    mov     24(%rsp), %rcx     # nl
    cmp     %rdx, %rcx
    jge     .L3_done_l
    
    xorpd   %xmm1, %xmm1       # accumulator
    mov     $0, %r8            # j
    
.L3_j:
    mov     8(%rsp), %rcx      # nj
    cmp     %r8, %rcx
    jge     .L3_done_j
    
    # E[i][j] = E + i*nj + j
    mov     8(%rsp), %rcx      # nj
    imul    %rax, %rcx         # rcx = i*nj
    add     %r8, %rcx          # rcx = i*nj + j
    lea     (%r9, %rcx, 8), %r10  # r10 = &E[i][j]
    
    # F[j][l] = F + j*nl + l
    mov     24(%rsp), %rcx     # nl
    imul    %r8, %rcx          # rcx = j*nl
    add     %rdx, %rcx         # rcx = j*nl + l
    lea     (%r12, %rcx, 8), %r13  # r13 = &F[j][l]
    
    movsd   (%r10), %xmm2
    movsd   (%r13), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    
    inc     %r8
    jmp     .L3_j
.L3_done_j:
    # Store G[i][l]
    # G[i][l] = G + i*nl + l
    mov     24(%rsp), %r8      # nl
    imul    %rax, %r8          # r8 = i*nl
    add     %rdx, %r8          # r8 = i*nl + l
    lea     (%r15, %r8, 8), %r8  # r8 = &G[i][l]
    movsd   %xmm1, (%r8)
    
    inc     %rdx
    jmp     .L3_l
.L3_done_l:
    inc     %rax
    jmp     .L3_i
.L3_done_i:
    
    # Epilogue
    add     $40, %rsp
    pop     %r11
    pop     %r10
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size mm3, .-mm3
