.code64
.globl mm2
.type mm2, @function
.text

mm2:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 32

    /* Save base pointers to stack locals */
    /* [rbp-48] = A, [rbp-56] = B, [rbp-64] = C, [rbp-72] = D */
    mov [rbp-48], r9
    mov [rbp-56], r10
    mov [rbp-64], r11
    mov [rbp-72], [rbp+16]

    /* Save scalar args to callee-saved registers */
    mov rbx, rdi        /* rbx = ni   */
    mov r12, rsi        /* r12 = nj   */
    mov r13, rdx        /* r13 = nk   */
    mov r14, rcx        /* r14 = nl   */
    mov r15, r8         /* r15 = tmp  */
    movapd xmm2, xmm0   /* xmm2 = alpha */
    movapd xmm3, xmm1   /* xmm3 = beta  */

    /* ===== PART 1: tmp = alpha * (A * B) ===== */
    /* tmp[i*nj+j] = alpha * sum_k A[i*nk+k] * B[k*nj+j] */
    xor rax, rax                /* i = 0 */
.Lp1_i:
    cmp rax, rbx
    jge .Lp1_done

    /* r8 = &A[i][0] = A + i*nk*8 */
    mov r8, [rbp-48]
    imul r9, rax, r13
    shl r9, 3
    add r8, r9

    xor rcx, rcx                /* j = 0 */
.Lp1_j:
    cmp rcx, r12
    jge .Lp1_i_next

    /* Accumulator */
    xorpd xmm0, xmm0

    /* r9 = &A[i][0], stride 8 */
    mov r9, r8
    /* r10 = &B[0][j] = B + j*8, stride nj*8 */
    mov r10, [rbp-56]
    mov r11, rcx
    shl r11, 3
    add r10, r11
    mov r11, r12
    shl r11, 3                  /* r11 = nj*8 (B column stride) */

    mov rsi, r13                /* k loop: nk iterations */
.Lp1_k:
    test rsi, rsi
    jz .Lp1_k_done
    movsd xmm4, (r9)
    movsd xmm5, (r10)
    mulsd xmm4, xmm5
    addsd xmm0, xmm4
    add r9, 8
    add r10, r11
    dec rsi
    jmp .Lp1_k
.Lp1_k_done:

    /* tmp[i*nj+j] = alpha * acc */
    mulsd xmm0, xmm2
    mov r9, r15
    imul r10, rax, r12
    add r10, rcx
    shl r10, 3
    add r9, r10
    movsd (r9), xmm0

    inc rcx
    jmp .Lp1_j
.Lp1_i_next:
    inc rax
    jmp .Lp1_i
.Lp1_done:

    /* ===== PART 2: D = beta*D + tmp * C ===== */
    /* D[i*nl+j] = beta*D[i*nl+j] + sum_k tmp[i*nj+k] * C[k*nl+j] */
    xor rax, rax                /* i = 0 */
.Lp2_i:
    cmp rax, rbx
    jge .Lp2_done

    /* r8 = &tmp[i][0] = tmp + i*nj*8 */
    mov r8, r15
    imul r9, rax, r12
    shl r9, 3
    add r8, r9

    /* r10 = &D[i][0] = D + i*nl*8 */
    mov r10, [rbp-72]
    imul r11, rax, r14
    shl r11, 3
    add r10, r11

    xor rcx, rcx                /* j = 0 */
.Lp2_j:
    cmp rcx, r14
    jge .Lp2_i_next

    /* r9 = &D[i][j] = D_row + j*8 */
    mov r9, r10
    mov r11, rcx
    shl r11, 3
    add r9, r11

    /* acc = beta * D[i][j] */
    movsd xmm0, (r9)
    mulsd xmm0, xmm3

    /* Dot product: tmp[i,:] . C[:,j] */
    /* r11 = &tmp[i][0], stride 8 */
    mov r11, r8
    /* rsi = &C[0][j] = C + j*8, stride nl*8 */
    mov rsi, [rbp-64]
    mov rdx, rcx
    shl rdx, 3
    add rsi, rdx
    mov rdx, r14
    shl rdx, 3                  /* rdx = nl*8 (C column stride) */

    mov r10, r12                /* loop count = nj */
.Lp2_k:
    test r10, r10
    jz .Lp2_k_done
    movsd xmm4, (r11)
    movsd xmm5, (rsi)
    mulsd xmm4, xmm5
    addsd xmm0, xmm4
    add r11, 8
    add rsi, rdx
    dec r10
    jmp .Lp2_k
.Lp2_k_done:

    /* D[i][j] = acc */
    movsd (r9), xmm0

    inc rcx
    jmp .Lp2_j
.Lp2_i_next:
    inc rax
    jmp .Lp2_i
.Lp2_done:

    /* Epilogue */
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.size mm2, .-mm2
