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
    subq    $32, %rsp       # Local space if needed

    # Load stack arguments
    movq    16(%rbp), %r10  # A
    movq    24(%rbp), %r11  # B
    movq    32(%rbp), %r12  # F
    movq    40(%rbp), %r13  # C
    movq    48(%rbp), %r14  # D
    movq    56(%rbp), %r15  # G

    # Register args: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # Save them to stack for easy reference
    movq    %rdi,  -8(%rbp)    # ni
    movq    %rsi, -16(%rbp)   # nj
    movq    %rdx, -24(%rbp)   # nk
    movq    %rcx, -32(%rbp)   # nl
    movq    %r8,  -40(%rbp)   # nm
    movq    %r9,  -48(%rbp)   # E

    # ===== Compute E = A * B =====
    # E[i][j] = sum_k A[i][k] * B[k][j]
    # A: ni x nk, B: nk x nj, E: ni x nj

    movq    -8(%rbp), %rax     # i = 0 initially? No, load ni
    # Let's use:
    # %rax = i, %rbx = j, %rcx = k
    movq    $0, %rax           # i
    movq    -8(%rbp), %r16     # ni (but -8(%rbp) is below rbp, might be ok)
    # Actually, let me just use the saved values directly with memory ops

    # i loop
    movq    $0, %rax
    .AB_i_loop:
        cmpq    -8(%rbp), %rax     # if i >= ni, break
        jge     .AB_done

        movq    $0, %rbx           # j
        .AB_j_loop:
            cmpq    -16(%rbp), %rbx  # if j >= nj, break
            jge     .AB_next_i

            # Compute E[i][j]
            xorpd   %xmm0, %xmm0     # sum = 0.0
            movq    $0, %rcx         # k
            .AB_k_loop:
                cmpq    -24(%rbp), %rcx  # if k >= nk, break
                jge     .AB_store

                # A[i][k] = A + (i*nk + k)
                # B[k][j] = B + (k*nj + j)
                movq    %rax, %r16
                imulq   -24(%rbp), %r16   # r16 = i * nk
                addq    %rcx, %r16         # r16 = i*nk + k
                movsd   (%r10, %r16), %xmm1   # A[i][k]

                movq    %rcx, %r17
                imulq   -16(%rbp), %r17   # r17 = k * nj
                addq    %rbx, %r17         # r17 = k*nj + j
                movsd   (%r11, %r17), %xmm2   # B[k][j]

                mulsd   %xmm2, %xmm1
                addsd   %xmm1, %xmm0

                incq    %rcx
                jmp     .AB_k_loop

            .AB_store:
                # Store to E[i][j] = E + i*nj + j
                movq    %rax, %r16
                imulq   -16(%rbp), %r16   # r16 = i * nj
                addq    %rbx, %r16         # r16 = i*nj + j
                movsd   %xmm0, (%r9, %r16)

                incq    %rbx
                jmp     .AB_j_loop
        .AB_next_i:
            incq    %rax
            jmp     .AB_i_loop
    .AB_done:

    # ===== Compute F = C * D =====
    # F[p][q] = sum_m C[p][m] * D[m][q]
    # C: nj x nm, D: nm x nl, F: nj x nl

    movq    $0, %rax           # p
    .CD_p_loop:
        cmpq    -16(%rbp), %rax    # if p >= nj, break
        jge     .CD_done

        movq    $0, %rbx           # q
        .CD_q_loop:
            cmpq    -32(%rbp), %rbx  # if q >= nl, break
            jge     .CD_next_p

            # Compute F[p][q]
            xorpd   %xmm0, %xmm0     # sum = 0.0
            movq    $0, %rcx         # m
            .CD_m_loop:
                cmpq    -40(%rbp), %rcx  # if m >= nm, break
                jge     .CD_store

                # C[p][m] = C + (p*nm + m)
                # D[m][q] = D + (m*nl + q)
                movq    %rax, %r16
                imulq   -40(%rbp), %r16   # r16 = p * nm
                addq    %rcx, %r16         # r16 = p*nm + m
                movsd   (%r13, %r16), %xmm1   # C[p][m]

                movq    %rcx, %r17
                imulq   -32(%rbp), %r17   # r17 = m * nl
                addq    %rbx, %r17         # r17 = m*nl + q
                movsd   (%r14, %r17), %xmm2   # D[m][q]

                mulsd   %xmm2, %xmm1
                addsd   %xmm1, %xmm0

                incq    %rcx
                jmp     .CD_m_loop

            .CD_store:
                # Store to F[p][q] = F + p*nl + q
                movq    %rax, %r16
                imulq   -32(%rbp), %r16   # r16 = p * nl
                addq    %rbx, %r16         # r16 = p*nl + q
                movsd   %xmm0, (%r12, %r16)

                incq    %rbx
                jmp     .CD_q_loop
        .CD_next_p:
            incq    %rax
            jmp     .CD_p_loop
    .CD_done:

    # ===== Compute G = E * F =====
    # G[i][j] = sum_p E[i][p] * F[p][j]
    # E: ni x nj, F: nj x nl, G: ni x nl

    movq    $0, %rax           # i
    .G_i_loop:
        cmpq    -8(%rbp), %rax     # if i >= ni, break
        jge     .G_done

        movq    $0, %rbx           # j
        .G_j_loop:
            cmpq    -32(%rbp), %rbx  # if j >= nl, break
            jge     .G_next_i

            # Compute G[i][j]
            xorpd   %xmm0, %xmm0     # sum = 0.0
            movq    $0, %rcx         # p
            .G_p_loop:
                cmpq    -16(%rbp), %rcx  # if p >= nj, break
                jge     .G_store

                # E[i][p] = E + (i*nj + p)
                # F[p][j] = F + (p*nl + j)
                movq    %rax, %r16
                imulq   -16(%rbp), %r16   # r16 = i * nj
                addq    %rcx, %r16         # r16 = i*nj + p
                movsd   (%r9, %r16), %xmm1   # E[i][p]

                movq    %rcx, %r17
                imulq   -32(%rbp), %r17   # r17 = p * nl
                addq    %rbx, %r17         # r17 = p*nl + j
                movsd   (%r12, %r17), %xmm2   # F[p][j]

                mulsd   %xmm2, %xmm1
                addsd   %xmm1, %xmm0

                incq    %rcx
                jmp     .G_p_loop

            .G_store:
                # Store to G[i][j] = G + i*nl + j
                movq    %rax, %r16
                imulq   -32(%rbp), %r16   # r16 = i * nl
                addq    %rbx, %r16         # r16 = i*nl + j
                movsd   %xmm0, (%r15, %r16)

                incq    %rbx
                jmp     .G_j_loop
        .G_next_i:
            incq    %rax
            jmp     .G_i_loop
    .G_done:

    addq    $32, %rsp
    popq    %rbp
    ret

.size mm3, .-mm3
