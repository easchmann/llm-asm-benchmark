/* call-id: 658862 */
.globl trmm
.text
trmm:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    /* rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B */

    lea (,%rdi,8), %r12       /* r12 = m*8  (row stride of A, bytes) */
    lea (,%rsi,8), %r13       /* r13 = n*8  (row stride of B, bytes) */

    mov %r13, %rbp
    and $-32, %rbp             /* rbp = floor(n,4)*8  (vector loop length in bytes) */

    mov %rsi, %rbx
    and $3, %rbx                /* rbx = n mod 4  (remainder element count) */

    vbroadcastsd %xmm0, %ymm15  /* ymm15 = alpha broadcast to all lanes */

    xor %r8, %r8                /* i = 0 */
    mov %rcx, %r9                /* r9 = Bi_ptr = B + i*n*8 */

.outer_loop:
    cmp %rdi, %r8
    jge .outer_done

    /* r14 = A_ki_ptr = A + (i+1)*m8 + i*8  (points at A[i+1][i]) */
    mov %r8, %rax
    inc %rax
    imul %r12, %rax
    add %rdx, %rax
    lea (%rax,%r8,8), %r14

    /* r10 = Bk_ptr = Bi_ptr + n8  (points at B[i+1][0]) */
    lea (%r9,%r13), %r10

    /* k = i+1 */
    mov %r8, %r15
    inc %r15

.k_loop:
    cmp %rdi, %r15
    jge .k_done

    vbroadcastsd (%r14), %ymm14   /* ymm14 = a = A[k][i], broadcast */

    xor %rsi, %rsi
.vec_loop:
    cmp %rbp, %rsi
    jge .vec_done
    vmulpd (%r10,%rsi), %ymm14, %ymm0
    vaddpd (%r9,%rsi), %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rsi)
    add $32, %rsi
    jmp .vec_loop
.vec_done:
    mov %rbx, %r11
.rem_loop:
    test %r11, %r11
    jz .rem_done
    movsd (%r10,%rsi), %xmm0
    mulsd %xmm14, %xmm0
    addsd (%r9,%rsi), %xmm0
    movsd %xmm0, (%r9,%rsi)
    add $8, %rsi
    dec %r11
    jmp .rem_loop
.rem_done:

    add %r12, %r14
    add %r13, %r10
    inc %r15
    jmp .k_loop

.k_done:
    /* multiply row i by alpha */
    xor %rsi, %rsi
.mul_vec:
    cmp %rbp, %rsi
    jge .mul_vec_done
    vmulpd (%r9,%rsi), %ymm15, %ymm0
    vmovupd %ymm0, (%r9,%rsi)
    add $32, %rsi
    jmp .mul_vec
.mul_vec_done:
    mov %rbx, %r11
.mul_rem:
    test %r11, %r11
    jz .mul_rem_done
    movsd (%r9,%rsi), %xmm0
    mulsd %xmm15, %xmm0
    movsd %xmm0, (%r9,%rsi)
    add $8, %rsi
    dec %r11
    jmp .mul_rem
.mul_rem_done:

    add %r13, %r9
    inc %r8
    jmp .outer_loop

.outer_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
