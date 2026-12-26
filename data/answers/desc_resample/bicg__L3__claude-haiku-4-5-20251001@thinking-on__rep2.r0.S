.text
.globl bicg

bicg:
    # Function: void bicg(long m, long n, const double *A, double *s,
    #                     double *q, const double *p, const double *r)
    #
    # Computes: q = A*p and s = A^T*r
    #
    # Arguments (System V AMD64 ABI):
    #   rdi = m (long)
    #   rsi = n (long)
    #   rdx = A (const double *)
    #   rcx = s (double *)
    #   r8 = q (double *)
    #   r9 = p (const double *)
    #   [rsp+8] = r (const double *) - 7th argument on stack

    # Load 7th argument from stack
    mov r10, [rsp + 8]

    # ===== PHASE 1: Compute q = A * p =====
    # For each row i: q[i] = sum_j A[i*m+j] * p[j]

    xor r11, r11            # r11 = i (row index, 0 to n-1)

.Lq_loop:
    cmp r11, rsi
    jge .Lq_done

    pxor xmm0, xmm0         # xmm0 = accumulator for q[i]

    xor r12, r12            # r12 = j (column index, 0 to m-1)

.Lq_inner_loop:
    cmp r12, rdi
    jge .Lq_inner_done

    # Compute index i*m + j for A[i*m+j]
    mov rax, r11
    imul rax, rdi           # rax = i*m
    add rax, r12            # rax = i*m + j

    # Load A[i*m+j] and p[j], multiply and accumulate
    movsd xmm1, [rdx + rax*8]  # xmm1 = A[i*m+j]
    movsd xmm2, [r9 + r12*8]   # xmm2 = p[j]
    mulsd xmm1, xmm2           # xmm1 = A[i*m+j] * p[j]
    addsd xmm0, xmm1           # xmm0 += xmm1

    inc r12
    jmp .Lq_inner_loop

.Lq_inner_done:
    movsd [r8 + r11*8], xmm0   # Store q[i]
    inc r11
    jmp .Lq_loop

.Lq_done:

    # ===== PHASE 2: Compute s = A^T * r =====
    # For each column j: s[j] = sum_i A[i*m+j] * r[i]

    xor r11, r11            # r11 = j (column index, 0 to m-1)

.Ls_loop:
    cmp r11, rdi
    jge .Ls_done

    pxor xmm0, xmm0         # xmm0 = accumulator for s[j]

    xor r12, r12            # r12 = i (row index, 0 to n-1)

.Ls_inner_loop:
    cmp r12, rsi
    jge .Ls_inner_done

    # Compute index i*m + j for A[i*m+j]
    mov rax, r12
    imul rax, rdi           # rax = i*m
    add rax, r11            # rax = i*m + j

    # Load A[i*m+j] and r[i], multiply and accumulate
    movsd xmm1, [rdx + rax*8]  # xmm1 = A[i*m+j]
    movsd xmm2, [r10 + r12*8]  # xmm2 = r[i]
    mulsd xmm1, xmm2           # xmm1 = A[i*m+j] * r[i]
    addsd xmm0, xmm1           # xmm0 += xmm1

    inc r12
    jmp .Ls_inner_loop

.Ls_inner_done:
    movsd [rcx + r11*8], xmm0   # Store s[j]
    inc r11
    jmp .Ls_loop

.Ls_done:
    ret
