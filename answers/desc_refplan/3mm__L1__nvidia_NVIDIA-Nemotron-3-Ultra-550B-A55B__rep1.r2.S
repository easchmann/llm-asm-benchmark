/*
 * mm3: Computes G = (A * B) * (C * D) via intermediate matrices E and F.
 * A: ni x nk, B: nk x nj, C: nj x nm, D: nm x nl,
 * E: ni x nj (scratch), F: nj x nl (scratch), G: ni x nl (output).
 * All matrices row-major, double precision.
 */
.section .text
.globl mm3
.type mm3, @function
mm3:
    /* Save callee-saved registers */
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp                # stack slot for row_stride_Y

    /* Stack layout after pushes and sub (rsp points to temp slot):
     *  0(%rsp)   : temporary (row_stride_Y)
     *  8(%rsp)   : saved rbx
     *  16(%rsp)  : saved rbp
     *  24(%rsp)  : saved r12
     *  32(%rsp)  : saved r13
     *  40(%rsp)  : saved r14
     *  48(%rsp)  : saved r15
     *  56(%rsp)  : return address
     *  64(%rsp)  : A
     *  72(%rsp)  : B
     *  80(%rsp)  : F
     *  88(%rsp)  : C
     *  96(%rsp)  : D
     *  104(%rsp) : G
     * Registers on entry (preserved throughout):
     *  rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
     */

    /* ================================================================
     * 1) E = A * B   (ni x nk) * (nk x nj) -> E (ni x nj)
     * ================================================================ */
    mov 64(%rsp), %r14          # A -> Y_base
    mov 72(%rsp), %r12          # B -> Z_base
    mov %r9, %r13               # E -> X_row_ptr
    /* p = ni (rdi), r = nk (rdx), q = nj (rsi) */
    mov %rsi, %r10
    and $-4, %r10               # r10 = q_vec = q & -4
    mov %rsi, %r11
    shl $3, %r11                # r11 = row_stride_X = 8*q
    mov %rdx, %rax
    shl $3, %rax                # row_stride_Y = 8*r
    mov %rax, (%rsp)            # save row_stride_Y

    xor %rbx, %rbx              # i = 0
.L1_i_loop:
    cmp %rdi, %rbx
    jge .L1_i_end

    /* Zero row X[i] */
    vxorpd %ymm0, %ymm0, %ymm0
    xor %rax, %rax
.L1_zero_vec:
    cmp %r10, %rax
    jge .L1_zero_scalar
    vmovupd %ymm0, (%r13, %rax, 8)
    add $4, %rax
    jmp .L1_zero_vec
.L1_zero_scalar:
    lea (%r13, %r10, 8), %rax
    mov %rsi, %rbp
    sub %r10, %rbp              # rbp = q - q_vec
    jz .L1_k_loop_start
    vxorpd %xmm0, %xmm0, %xmm0
.L1_zero_scalar_loop:
    vmovsd %xmm0, (%rax)
    add $8, %rax
    dec %rbp
    jnz .L1_zero_scalar_loop

.L1_k_loop_start:
    mov %r12, %r15              # Z_row_ptr = Z_base
    xor %rbp, %rbp              # k = 0
.L1_k_loop:
    cmp %rdx, %rbp
    jge .L1_k_end

    vbroadcastsd (%r14, %rbp, 8), %ymm0   # broadcast Y[i][k]

    xor %rax, %rax
.L1_j_vec_loop:
    cmp %r10, %rax
    jge .L1_j_scalar_loop
    vmovupd (%r13, %rax, 8), %ymm1
    vmovupd (%r15, %rax, 8), %ymm2
    vfmadd231pd %ymm2, %ymm0, %ymm1
    vmovupd %ymm1, (%r13, %rax, 8)
    add $4, %rax
    jmp .L1_j_vec_loop

.L1_j_scalar_loop:
    mov %r10, %rax
.L1_j_scalar_loop_body:
    cmp %rsi, %rax
    jge .L1_j_scalar_done
    vmovsd (%r13, %rax, 8), %xmm1
    vmovsd (%r15, %rax, 8), %xmm2
    vfmadd231sd %xmm2, %xmm0, %xmm1   # xmm0 is lower half of ymm0
    vmovsd %xmm1, (%r13, %rax, 8)
    inc %rax
    jmp .L1_j_scalar_loop_body

.L1_j_scalar_done:
    add %r11, %r15              # advance Z_row_ptr
    inc %rbp
    jmp .L1_k_loop

.L1_k_end:
    add %r11, %r13              # advance X_row_ptr
    mov (%rsp), %rax            # load row_stride_Y
    add %rax, %r14              # advance Y_row_ptr
    inc %rbx
    jmp .L1_i_loop

.L1_i_end:

    /* ================================================================
     * 2) F = C * D   (nj x nm) * (nm x nl) -> F (nj x nl)
     * ================================================================ */
    mov 88(%rsp), %r14          # C -> Y_base
    mov 96(%rsp), %r12          # D -> Z_base
    mov 80(%rsp), %r13          # F -> X_row_ptr
    /* p = nj (rsi), r = nm (r8), q = nl (rcx) */
    mov %rcx, %r10
    and $-4, %r10               # q_vec
    mov %rcx, %r11
    shl $3, %r11                # row_stride_X
    mov %r8, %rax
    shl $3, %rax                # row_stride_Y
    mov %rax, (%rsp)

    xor %rbx, %rbx
.L2_i_loop:
    cmp %rsi, %rbx
    jge .L2_i_end

    vxorpd %ymm0, %ymm0, %ymm0
    xor %rax, %rax
.L2_zero_vec:
    cmp %r10, %rax
    jge .L2_zero_scalar
    vmovupd %ymm0, (%r13, %rax, 8)
    add $4, %rax
    jmp .L2_zero_vec
.L2_zero_scalar:
    lea (%r13, %r10, 8), %rax
    mov %rcx, %rbp
    sub %r10, %rbp
    jz .L2_k_loop_start
    vxorpd %xmm0, %xmm0, %xmm0
.L2_zero_scalar_loop:
    vmovsd %xmm0, (%rax)
    add $8, %rax
    dec %rbp
    jnz .L2_zero_scalar_loop

.L2_k_loop_start:
    mov %r12, %r15
    xor %rbp, %rbp
.L2_k_loop:
    cmp %r8, %rbp
    jge .L2_k_end

    vbroadcastsd (%r14, %rbp, 8), %ymm0

    xor %rax, %rax
.L2_j_vec_loop:
    cmp %r10, %rax
    jge .L2_j_scalar_loop
    vmovupd (%r13, %rax, 8), %ymm1
    vmovupd (%r15, %rax, 8), %ymm2
    vfmadd231pd %ymm2, %ymm0, %ymm1
    vmovupd %ymm1, (%r13, %rax, 8)
    add $4, %rax
    jmp .L2_j_vec_loop

.L2_j_scalar_loop:
    mov %r10, %rax
.L2_j_scalar_loop_body:
    cmp %rcx, %rax
    jge .L2_j_scalar_done
    vmovsd (%r13, %rax, 8), %xmm1
    vmovsd (%r15, %rax, 8), %xmm2
    vfmadd231sd %xmm2, %xmm0, %xmm1
    vmovsd %xmm1, (%r13, %rax, 8)
    inc %rax
    jmp .L2_j_scalar_loop_body

.L2_j_scalar_done:
    add %r11, %r15
    inc %rbp
    jmp .L2_k_loop

.L2_k_end:
    add %r11, %r13
    mov (%rsp), %rax
    add %rax, %r14
    inc %rbx
    jmp .L2_i_loop

.L2_i_end:

    /* ================================================================
     * 3) G = E * F   (ni x nj) * (nj x nl) -> G (ni x nl)
     * ================================================================ */
    mov %r9, %r14               # E -> Y_base
    mov 80(%rsp), %r12          # F -> Z_base
    mov 104(%rsp), %r13         # G -> X_row_ptr
    /* p = ni (rdi), r = nj (rsi), q = nl (rcx) */
    mov %rcx, %r10
    and $-4, %r10
    mov %rcx, %r11
    shl $3, %r11
    mov %rsi, %rax
    shl $3, %rax
    mov %rax, (%rsp)

    xor %rbx, %rbx
.L3_i_loop:
    cmp %rdi, %rbx
    jge .L3_i_end

    vxorpd %ymm0, %ymm0, %ymm0
    xor %rax, %rax
.L3_zero_vec:
    cmp %r10, %rax
    jge .L3_zero_scalar
    vmovupd %ymm0, (%r13, %rax, 8)
    add $4, %rax
    jmp .L3_zero_vec
.L3_zero_scalar:
    lea (%r13, %r10, 8), %rax
    mov %rcx, %rbp
    sub %r10, %rbp
    jz .L3_k_loop_start
    vxorpd %xmm0, %xmm0, %xmm0
.L3_zero_scalar_loop:
    vmovsd %xmm0, (%rax)
    add $8, %rax
    dec %rbp
    jnz .L3_zero_scalar_loop

.L3_k_loop_start:
    mov %r12, %r15
    xor %rbp, %rbp
.L3_k_loop:
    cmp %rsi, %rbp
    jge .L3_k_end

    vbroadcastsd (%r14, %rbp, 8), %ymm0

    xor %rax, %rax
.L3_j_vec_loop:
    cmp %r10, %rax
    jge .L3_j_scalar_loop
    vmovupd (%r13, %rax, 8), %ymm1
    vmovupd (%r15, %rax, 8), %ymm2
    vfmadd231pd %ymm2, %ymm0, %ymm1
    vmovupd %ymm1, (%r13, %rax, 8)
    add $4, %rax
    jmp .L3_j_vec_loop

.L3_j_scalar_loop:
    mov %r10, %rax
.L3_j_scalar_loop_body:
    cmp %rcx, %rax
    jge .L3_j_scalar_done
    vmovsd (%r13, %rax, 8), %xmm1
    vmovsd (%r15, %rax, 8), %xmm2
    vfmadd231sd %xmm2, %xmm0, %xmm1
    vmovsd %xmm1, (%r13, %rax, 8)
    inc %rax
    jmp .L3_j_scalar_loop_body

.L3_j_scalar_done:
    add %r11, %r15
    inc %rbp
    jmp .L3_k_loop

.L3_k_end:
    add %r11, %r13
    mov (%rsp), %rax
    add %rax, %r14
    inc %rbx
    jmp .L3_i_loop

.L3_i_end:

    /* Restore registers and return */
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    vzeroupper
    ret

.size mm3, .-mm3
