	.text
	.globl syrk
	.type syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# Arguments per System V AMD64 ABI:
# rdi = n
# rsi = m
# xmm0 = alpha
# xmm1 = beta
# rdx = C
# rcx = A

syrk:
    push    rbx
    push    rbp
    push    r12
    push    r13
    push    r14
    push    r15
    mov     rbp, rsp

    # Save parameters
    mov     rbx, rdi            # rbx = n
    mov     r12, rsi            # r12 = m
    movsd   xmm2, xmm0          # xmm2 = alpha
    movsd   xmm3, xmm1          # xmm3 = beta
    mov     r14, rdx            # r14 = C
    mov     r15, rcx            # r15 = A

    # Outer loop: i from 0 to n-1
    xor     r13d, r13d          # r13 = i (use 32-bit to zero upper bits)

.syrk_outer:
    cmp     r13, rbx
    jge     .syrk_done

    # i = r13
    # Compute pointer to A[i]
    # A[i] starts at A + i * m * 8
    mov     r11, r13
    imul    r11, r12
    shl     r11, 3
    lea     r10, [r15 + r11]    # r10 = &A[i][0]

    # Inner loop: j from 0 to i
    xor     r11d, r11d          # r11 = j (use 32-bit to zero upper bits)

.syrk_inner:
    cmp     r11, r13
    jg      .syrk_next_i

    # j = r11
    # Compute pointer to A[j]
    # A[j] starts at A + j * m * 8
    mov     rax, r11
    imul    rax, r12
    shl     rax, 3
    lea     r9, [r15 + rax]     # r9 = &A[j][0]

    # Compute dot product: sum_{k=0}^{m-1} A[i][k] * A[j][k]
    xorpd   xmm5, xmm5          # accumulator = 0
    xor     rax, rax            # k = 0 (32-bit zero clears upper bits)

.syrk_dot:
    cmp     rax, r12
    jge     .syrk_dot_done

    movsd   xmm6, [r10 + rax*8]    # A[i][k]
    movsd   xmm7, [r9 + rax*8]     # A[j][k]
    mulsd   xmm6, xmm7
    addsd   xmm5, xmm6
    inc     rax
    jmp     .syrk_dot

.syrk_dot_done:
    # xmm5 = dot product
    # Compute C[i][j] = alpha * dot + beta * C[i][j]
    # C[i][j] is at C + (i * n + j) * 8
    mov     rax, r13
    imul    rax, rbx
    add     rax, r11
    shl     rax, 3
    lea     r8, [r14 + rax]       # r8 = &C[i][j]

    # Load old C[i][j]
    movsd   xmm4, [r8]
    mulsd   xmm4, xmm3            # beta * C[i][j]
    mulsd   xmm5, xmm2            # alpha * dot
    addsd   xmm4, xmm5            # beta*C + alpha*dot
    movsd   [r8], xmm4

    inc     r11
    jmp     .syrk_inner

.syrk_next_i:
    inc     r13
    jmp     .syrk_outer

.syrk_done:
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbp
    pop     rbx
    ret

	.size syrk, .-syrk
