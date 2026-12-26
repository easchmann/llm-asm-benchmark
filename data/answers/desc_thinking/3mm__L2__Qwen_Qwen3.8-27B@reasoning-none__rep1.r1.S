.text
.globl mm3
.type mm3, @function

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D,
#          double *G)
#
# System V: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
# Stack: A, B, F, C, D, G
#
# Computes G = (A*B)*(C*D)
# Uses E as scratch for A*B, F as scratch for C*D

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $64, %rsp       # Align and space for arguments

    # Load stack arguments
    # After push rbp, the stack has:
    # [rbp] = old rbp
    # [rbp+8] = return address
    # [rbp+16] = A
    # [rbp+24] = B
    # [rbp+32] = F
    # [rbp+40] = C
    # [rbp+48] = D
    # [rbp+56] = G
    movq    16(%rbp), %r10  # A
    movq    24(%rbp), %r11  # B
    movq    32(%rbp), %r12  # F
    movq    40(%rbp), %r13  # C
    movq    48(%rbp), %r14  # D
    movq    56(%rbp), %r15  # G

    # Save register arguments to stack
    movq    %rdi, -8(%rbp)    # ni
    movq    %rsi, -16(%rbp)   # nj
    movq    %rdx, -24(%rbp)   # nk
    movq    %rcx, -32(%rbp)   # nl
    movq    %r8,  -40(%rbp)   # nm
    movq    %r9,  -48(%rbp)   # E

    # ===== Compute E = A * B =====
    # E[i][j] = sum_k A[i][k] * B[k][j]
    # A: ni x nk, B: nk x nj, E: ni x nj

    movq    $0, %rax           # i
.LAB_i_loop:
    cmpq    -8(%rbp), %rax     # if i >= ni, break
    jge     .LAB_done

    # Precompute i*nk and i*nj for this iteration
    movq    %rax, %r16
    imulq   -24(%rbp), %r16    # r16 = i * nk (base for A)
    movq    %rax, %r17
    imulq   -16(%rbp), %r17    # r17 = i * nj (base for E)

    movq    $0, %rbx           # j
.LAB_j_loop:
    cmpq    -16(%rbp), %rbx    # if j >= nj, break
    jge     .LAB_next_i

    # Compute E[i][j]
    xorpd   %xmm0, %xmm0       # sum = 0.0
    movq    $0, %rcx           # k
.LAB_k_loop:
    cmpq    -24(%rbp), %rcx    # if k >= nk, break
    jge     .LAB_store

    # A[i][k] = A + (i*nk + k)
    movq    %r16, %r18
    addq    %rcx, %r18
    movsd   (%r10, %r18), %xmm1   # A[i][k]

    # B[k][j] = B + (k*nj + j)
    movq    %rcx, %r18
    imulq   -16(%rbp), %r18   # r18 = k * nj
    addq    %rbx, %r18         # r18 = k*nj + j
    movsd   (%r11, %r18), %xmm2   # B[k][j]

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rcx
    jmp     .LAB_k_loop

.LAB_store:
    # Store to E[i][j] = E + i*nj + j
    movq    %r17, %r18
    addq    %rbx, %r18
    movsd   %xmm0, (%r9, %r18)

    incq    %rbx
    jmp     .LAB_j_loop
.LAB_next_i:
    incq    %rax
    jmp     .LAB_i_loop
.LAB_done:

    # ===== Compute F = C * D =====
    # F[p][q] = sum_m C[p][m] * D[m][q]
    # C: nj x nm, D: nm x nl, F: nj x nl

    movq    $0, %rax           # p
.LCD_p_loop:
    cmpq    -16(%rbp), %rax    # if p >= nj, break
    jge     .LCD_done

    # Precompute p*nm and p*nl for this iteration
    movq    %rax, %r16
    imulq   -40(%rbp), %r16    # r16 = p * nm (base for C)
    movq    %rax, %r17
    imulq   -32(%rbp), %r17    # r17 = p * nl (base for F)

    movq    $0, %rbx           # q
.LCD_q_loop:
    cmpq    -32(%rbp), %rbx    # if q >= nl, break
    jge     .LCD_next_p

    # Compute F[p][q]
    xorpd   %xmm0, %xmm0       # sum = 0.0
    movq    $0, %rcx           # m
.LCD_m_loop:
    cmpq    -40(%rbp), %rcx    # if m >= nm, break
    jge     .LCD_store

    # C[p][m] = C + (p*nm + m)
    movq    %r16, %r18
    addq    %rcx, %r18
    movsd   (%r13, %r18), %xmm1   # C[p][m]

    # D[m][q] = D + (m*nl + q)
    movq    %rcx, %r18
    imulq   -32(%rbp), %r18   # r18 = m * nl
    addq    %rbx, %r18         # r18 = m*nl + q
    movsd   (%r14, %r18), %xmm2   # D[m][q]

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rcx
    jmp     .LCD_m_loop

.LCD_store:
    # Store to F[p][q] = F + p*nl + q
    movq    %r17, %r18
    addq    %rbx, %r18
    movsd   %xmm0, (%r12, %r18)

    incq    %rbx
    jmp     .LCD_q_loop
.LCD_next_p:
    incq    %rax
    jmp     .LCD_p_loop
.LCD_done:

    # ===== Compute G = E * F =====
    # G[i][j] = sum_p E[i][p] * F[p][j]
    # E: ni x nj, F: nj x nl, G: ni x nl

    movq    $0, %rax           # i
.LG_i_loop:
    cmpq    -8(%rbp), %rax     # if i >= ni, break
    jge     .LG_done

    # Precompute i*nj and i*nl for this iteration
    movq    %rax, %r16
    imulq   -16(%rbp), %r16    # r16 = i * nj (base for E)
    movq    %rax, %r17
    imulq   -32(%rbp), %r17    # r17 = i * nl (base for G)

    movq    $0, %rbx           # j
.LG_j_loop:
    cmpq    -32(%rbp), %rbx    # if j >= nl, break
    jge     .LG_next_i

    # Compute G[i][j]
    xorpd   %xmm0, %xmm0       # sum = 0.0
    movq    $0, %rcx           # p
.LG_p_loop:
    cmpq    -16(%rbp), %rcx    # if p >= nj, break
    jge     .LG_store

    # E[i][p] = E + (i*nj + p)
    movq    %r16, %r18
    addq    %rcx, %r18
    movsd   (%r9, %r18), %xmm1   # E[i][p]

    # F[p][j] = F + (p*nl + j)
    movq    %rcx, %r18
    imulq   -32(%rbp), %r18   # r18 = p * nl
    addq    %rbx, %r18         # r18 = p*nl + j
    movsd   (%r12, %r18), %xmm2   # F[p][j]

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rcx
    jmp     .LG_p_loop

.LG_store:
    # Store to G[i][j] = G + i*nl + j
    movq    %r17, %r18
    addq    %rbx, %r18
    movsd   %xmm0, (%r15, %r18)

    incq    %rbx
    jmp     .LG_j_loop
.LG_next_i:
    incq    %rax
    jmp     .LG_i_loop
.LG_done:

    addq    $64, %rsp
    popq    %rbp
    ret

.size mm3, .-mm3
