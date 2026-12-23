.text
.globl mm3

.macro MATMUL
    /* rdi = rows, rsi = common, rdx = cols, rcx = X, r8 = Y, r9 = M */
    mov r14, rsi
    shl r14, 3                /* common_bytes = common * 8 */
    mov r15, rdx
    shl r15, 3                /* cols_bytes = cols * 8 */

    mov r11, rcx              /* row_X = X */
    mov rax, r9               /* row_M = M */
    xor r10, r10              /* i = 0 */

.loop_i\@:
    cmp r10, rdi
    jge .end_i\@

    xor r13, r13              /* j_chunk = 0 (byte offset) */

.loop_j\@:
    cmp r13, r15
    jge .end_j\@

    vxorpd ymm0, ymm0, ymm0
    vxorpd ymm1, ymm1, ymm1
    vxorpd ymm2, ymm2, ymm2
    vxorpd ymm3, ymm3, ymm3

    xor rbx, rbx              /* k = 0 */
    mov r12, r8
    add r12, r13              /* row_Y = Y + j_chunk */

.loop_k\@:
    cmp rbx, rsi
    jge .end_k\@

    vmovsd xmm4, [r11 + rbx*8]
    vbroadcastsd ymm4, xmm4

    vmovupd ymm5, [r12]
    vmulpd ymm5, ymm4, ymm5
    vaddpd ymm0, ymm0, ymm5
    vmovupd ymm5, [r12 + 32]
    vmulpd ymm5, ymm4, ymm5
    vaddpd ymm1, ymm1, ymm5
    vmovupd ymm5, [r12 + 64]
    vmulpd ymm5, ymm4, ymm5
    vaddpd ymm2, ymm2, ymm5
    vmovupd ymm5, [r12 + 96]
    vmulpd ymm5, ymm4, ymm5
    vaddpd ymm3, ymm3, ymm5

    add r12, r15              /* row_Y += cols_bytes */
    inc rbx
    jmp .loop_k\@

.end_k\@:
    vmovupd [rax + r13], ymm0
    vmovupd [rax + r13 + 32], ymm1
    vmovupd [rax + r13 + 64], ymm2
    vmovupd [rax + r13 + 96], ymm3

    add r13, 128              /* next j_chunk (16 doubles = 128 bytes) */
    jmp .loop_j\@

.end_j\@:
    /* Handle remainder columns (cols % 16) */
    mov rcx, rdx
    and rcx, -16              /* rcx = cols rounded down to multiple of 16 */
    cmp rcx, rdx
    jge .remainder_done\@

    mov rbx, rcx              /* j = rcx */

.remainder_j\@:
    cmp rbx, rdx
    jge .remainder_done\@

    vxorpd xmm0, xmm0, xmm0   /* sum = 0 */
    mov r13, r8
    lea r13, [r13 + rbx*8]    /* row_Y = Y + j*8 */
    xor r12, r12              /* k = 0 */

.remainder_k\@:
    cmp r12, rsi
    jge .remainder_k_end\@

    vmovsd xmm1, [r11 + r12*8]
    vmovsd xmm2, [r13]
    vmulsd xmm1, xmm1, xmm2
    vaddsd xmm0, xmm0, xmm1

    add r13, r15              /* row_Y += cols_bytes */
    inc r12
    jmp .remainder_k\@

.remainder_k_end\@:
    vmovsd [rax + rbx*8], xmm0

    inc rbx
    jmp .remainder_j\@

.remainder_done\@:
    add r11, r14              /* row_X += common_bytes */
    add rax, r15              /* row_M += cols_bytes */
    inc r10
    jmp .loop_i\@

.end_i\@:
.endm

mm3:
    /* Save callee-saved registers */
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15

    /* Save dimensions and E pointer to red zone (below rsp) */
    mov [rsp - 8],  rdi       /* ni */
    mov [rsp - 16], rsi       /* nj */
    mov [rsp - 24], rdx       /* nk */
    mov [rsp - 32], rcx       /* nl */
    mov [rsp - 40], r8        /* nm */
    mov [rsp - 48], r9        /* E */

    /* Stack layout after 6 pushes:
     * rsp+56 = A, rsp+64 = B, rsp+72 = F,
     * rsp+80 = C, rsp+88 = D, rsp+96 = G
     */

    /* First multiplication: E = A * B (ni x nk * nk x nj -> ni x nj) */
    mov rdi, [rsp - 8]        /* rows = ni */
    mov rsi, [rsp - 24]       /* common = nk */
    mov rdx, [rsp - 16]       /* cols = nj */
    mov rcx, [rsp + 56]       /* X = A */
    mov r8,  [rsp + 64]       /* Y = B */
    /* r9 already holds E */
    MATMUL

    /* Second multiplication: F = C * D (nj x nm * nm x nl -> nj x nl) */
    mov rdi, [rsp - 16]       /* rows = nj */
    mov rsi, [rsp - 40]       /* common = nm */
    mov rdx, [rsp - 32]       /* cols = nl */
    mov rcx, [rsp + 80]       /* X = C */
    mov r8,  [rsp + 88]       /* Y = D */
    mov r9,  [rsp + 72]       /* M = F */
    MATMUL

    /* Third multiplication: G = E * F (ni x nj * nj x nl -> ni x nl) */
    mov rdi, [rsp - 8]        /* rows = ni */
    mov rsi, [rsp - 16]       /* common = nj */
    mov rdx, [rsp - 32]       /* cols = nl */
    mov rcx, [rsp - 48]       /* X = E */
    mov r8,  [rsp + 72]       /* Y = F */
    mov r9,  [rsp + 96]       /* M = G */
    MATMUL

    /* Restore callee-saved registers */
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
