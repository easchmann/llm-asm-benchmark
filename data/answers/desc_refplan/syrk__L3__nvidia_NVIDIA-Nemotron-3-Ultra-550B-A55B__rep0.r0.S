.text
.globl syrk
.type syrk, @function
syrk:
    push rbx
    push r12
    push r13

    /* rbx = m & -4 (multiple of 4) */
    mov rbx, rsi
    and rbx, -4

    /* r13 = A base, r8 = row i of A, r9 = row i of C */
    mov r13, rcx          /* A base */
    mov r8, r13           /* row i of A */
    mov r9, rdx           /* row i of C */

    /* rcx = 8*m (row stride for A), r12 = 8*n (row stride for C) */
    mov rcx, rsi
    shl rcx, 3            /* 8*m */
    mov r12, rdi
    shl r12, 3            /* 8*n */

    xor rdx, rdx          /* i = 0 */

.Louter:
    cmp rdx, rdi
    jge .Louter_done

    xor r11, r11          /* j = 0 */
    mov r10, r13          /* row j of A = A base */

.Linner:
    cmp r11, rdx
    jg .Linner_done

    /* dot product of row i (r8) and row j (r10) */
    vxorpd ymm2, ymm2, ymm2
    xor rax, rax
    test rbx, rbx
    jz .Lvector_done

.Lvector_loop:
    vmovupd ymm3, [r8 + rax*8]
    vmulpd ymm3, ymm3, [r10 + rax*8]
    vaddpd ymm2, ymm2, ymm3
    add rax, 4
    cmp rax, rbx
    jl .Lvector_loop

.Lvector_done:
    /* reduce ymm2 (4 lanes) to scalar in xmm2 */
    vextractf128 xmm3, ymm2, 1
    vaddpd xmm2, xmm2, xmm3
    vhaddpd xmm2, xmm2, xmm2

    /* scalar tail k = rbx .. m-1 */
    vxorpd xmm3, xmm3, xmm3
    mov rax, rbx
    cmp rax, rsi
    jge .Lscalar_done

.Lscalar_loop:
    vmovsd xmm4, [r8 + rax*8]
    vmulsd xmm4, xmm4, [r10 + rax*8]
    vaddsd xmm3, xmm3, xmm4
    inc rax
    cmp rax, rsi
    jl .Lscalar_loop

.Lscalar_done:
    vaddsd xmm2, xmm2, xmm3        /* xmm2 = dot product */

    /* C[i][j] = beta * C[i][j] + alpha * dot */
    vmovsd xmm3, [r9 + r11*8]
    vmulsd xmm3, xmm3, xmm1        /* beta * C[i][j] */
    vmulsd xmm2, xmm2, xmm0        /* alpha * dot */
    vaddsd xmm2, xmm3, xmm2
    vmovsd [r9 + r11*8], xmm2

    inc r11
    add r10, rcx                   /* next row of A */
    jmp .Linner

.Linner_done:
    add r8, rcx                    /* next row of A */
    add r9, r12                    /* next row of C */
    inc rdx                        /* i++ */
    jmp .Louter

.Louter_done:
    pop r13
    pop r12
    pop rbx
    vzeroupper
    ret

.size syrk, .-syrk
