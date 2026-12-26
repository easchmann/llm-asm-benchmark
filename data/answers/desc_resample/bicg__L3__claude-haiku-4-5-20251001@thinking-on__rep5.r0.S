.globl bicg
.text
bicg:
    push %r12                   # save callee-saved register

    # Arguments (System V x86-64 ABI):
    # rdi = m (long)
    # rsi = n (long)
    # rdx = A (const double *)
    # rcx = s (double *)
    # r8 = q (double *)
    # r9 = p (const double *)
    # stack+16 = r (const double *) [after push %r12]

    mov 16(%rsp), %r12          # load r pointer

    # Compute q = A * p
    # For each row i: q[i] = sum_j A[i*m+j] * p[j]
    xor %rax, %rax              # i = 0

.L_q_rows:
    cmp %rsi, %rax              # i < n?
    jge .L_compute_s            # if not, done with q

    pxor %xmm0, %xmm0           # accumulator = 0.0
    xor %r10, %r10              # j = 0

    # Compute row pointer: rdx + i*m*8
    mov %rax, %r11
    imul %rdi, %r11             # r11 = i * m
    lea (%rdx, %r11, 8), %r11   # r11 points to A[i*m]

.L_q_cols:
    cmp %rdi, %r10              # j < m?
    jge .L_q_store_i

    movsd (%r11, %r10, 8), %xmm1  # xmm1 = A[i*m+j]
    movsd (%r9, %r10, 8), %xmm2   # xmm2 = p[j]

    mulsd %xmm2, %xmm1          # multiply
    addsd %xmm1, %xmm0          # accumulate

    inc %r10
    jmp .L_q_cols

.L_q_store_i:
    movsd %xmm0, (%r8, %rax, 8) # q[i] = accumulator

    inc %rax
    jmp .L_q_rows

.L_compute_s:
    # Compute s = A^T * r
    # For each column j: s[j] = sum_i A[i*m+j] * r[i]
    xor %rax, %rax              # j = 0

.L_s_cols:
    cmp %rdi, %rax              # j < m?
    jge .L_done

    pxor %xmm0, %xmm0           # accumulator = 0.0
    xor %r10, %r10              # i = 0

.L_s_rows:
    cmp %rsi, %r10              # i < n?
    jge .L_s_store_j

    # Compute element index: i*m + j
    mov %r10, %r11
    imul %rdi, %r11             # r11 = i * m
    add %rax, %r11              # r11 = i*m + j

    movsd (%rdx, %r11, 8), %xmm1  # xmm1 = A[i*m+j]
    movsd (%r12, %r10, 8), %xmm2  # xmm2 = r[i]

    mulsd %xmm2, %xmm1          # multiply
    addsd %xmm1, %xmm0          # accumulate

    inc %r10
    jmp .L_s_rows

.L_s_store_j:
    movsd %xmm0, (%rcx, %rax, 8) # s[j] = accumulator

    inc %rax
    jmp .L_s_cols

.L_done:
    pop %r12                    # restore callee-saved register
    ret
