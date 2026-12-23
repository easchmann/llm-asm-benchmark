#include <sys/asm.h>

/*
 * Matrix multiplication kernel macro.
 * Computes X = Y * Z where:
 *   Y is p x r (row-major, leading dimension r)
 *   Z is r x q (row-major, leading dimension q)
 *   X is p x q (row-major, leading dimension q)
 *
 * Registers used (clobbered): rax, rbx, rbp, r8, r10, r11, r12, r13, r14, r15, ymm0-ymm2
 * Input registers (read-only): \p_reg, \r_reg, \q_reg, \Y_base, \Z_base, \X_base
 */
.macro matmul p_reg r_reg q_reg Y_base Z_base X_base
    /* Set up loop constants */
    mov \q_reg, %r10
    and \$~3, %r10              # r10 = q & -4 (vectorizable columns)
    mov \q_reg, %r11
    shl \$3, %r11               # r11 = 8*q (row stride of X and Z)
    mov \r_reg, %r8
    shl \$3, %r8                # r8  = 8*r (row stride of Y)

    mov \Z_base, %r12           # r12 = base of Z
    mov \X_base, %r13           # r13 = current row of X
    mov \Y_base, %r14           # r14 = current row of Y

    xor %rbx, %rbx              # i = 0
.L_i_loop_\@:
    cmp \p_reg, %rbx
    jge .L_i_end_\@

    mov %r12, %r15              # r15 = current row of Z (starts at Z_base)

    /* Zero row X[i] */
    vxorpd %ymm0, %ymm0, %ymm0
    xor %rax, %rax
.L_zero_vec_\@:
    cmp %r10, %rax
    jge .L_zero_scalar_\@
    vmovupd %ymm0, (%r13, %rax, 8)
    add \$4, %rax
    jmp .L_zero_vec_\@
.L_zero_scalar_\@:
    lea (%r13, %r10, 8), %rax   # pointer to first scalar element
    mov \q_reg, %rbp
    sub %r10, %rbp              # rbp = q - q_vec
    jz .L_k_loop_start_\@
    vxorpd %xmm0, %xmm0, %xmm0
.L_zero_scalar_loop_\@:
    vmovsd %xmm0, (%rax)
    add \$8, %rax
    dec %rbp
    jnz .L_zero_scalar_loop_\@

.L_k_loop_start_\@:
    xor %rbp, %rbp              # k = 0
.L_k_loop_\@:
    cmp \r_reg, %rbp
    jge .L_k_end_\@

    /* Broadcast Y[i][k] */
    vbroadcastsd (%r14, %rbp, 8), %ymm0

    /* Vectorized inner product over j */
    xor %rax, %rax
.L_j_vec_loop_\@:
    cmp %r10, %rax
    jge .L_j_scalar_loop_\@

    vmovupd (%r13, %rax, 8), %ymm1     # load X[i][j:j+4]
    vmovupd (%r15, %rax, 8), %ymm2     # load Z[k][j:j+4]
    vfmadd231pd %ymm2, %ymm0, %ymm1    # ymm1 += ymm0 * ymm2
    vmovupd %ymm1, (%r13, %rax, 8)     # store X[i][j:j+4]

    add \$4, %rax
    jmp .L_j_vec_loop_\@

.L_j_scalar_loop_\@:
    mov %r10, %rax
.L_j_scalar_loop_body_\@:
    cmp \q_reg, %rax
    jge .L_j_scalar_done_\@

    vmovsd (%r13, %rax, 8), %xmm1      # load X[i][j]
    vmovsd (%r15, %rax, 8), %xmm2      # load Z[k][j]
    vfmadd231sd %xmm2, %xmm0, %xmm1    # xmm1 += xmm0 * xmm2
    vmovsd %xmm1, (%r13, %rax, 8)      # store X[i][j]

    inc %rax
    jmp .L_j_scalar_loop_body_\@

.L_j_scalar_done_\@:
    add %r11, %r15            # advance to next row of Z (r15 += 8*q)
    inc %rbp
    jmp .L_k_loop_\@

.L_k_end_\@:
    add %r11, %r13            # advance to next row of X (r13 += 8*q)
    add %r8, %r14             # advance to next row of Y (r14 += 8*r)
    inc %rbx
    jmp .L_i_loop_\@

.L_i_end_\@:
.endm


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

    /* Stack arguments after pushes (48 bytes):
     *  56(%rsp): A
     *  64(%rsp): B
     *  72(%rsp): F
     *  80(%rsp): C
     *  88(%rsp): D
     *  96(%rsp): G
     * Registers on entry:
     *  rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
     */

    /* 1) E = A * B   (ni x nk) * (nk x nj) -> E (ni x nj) */
    mov 56(%rsp), %rax        # A
    mov 64(%rsp), %r10        # B
    matmul %rdi, %rdx, %rsi, %rax, %r10, %r9

    /* 2) F = C * D   (nj x nm) * (nm x nl) -> F (nj x nl) */
    mov 80(%rsp), %rax        # C
    mov 88(%rsp), %r10        # D
    mov 72(%rsp), %r11        # F
    matmul %rsi, %r8, %rcx, %rax, %r10, %r11

    /* 3) G = E * F   (ni x nj) * (nj x nl) -> G (ni x nl) */
    mov 72(%rsp), %rax        # F
    mov 96(%rsp), %r10        # G
    matmul %rdi, %rsi, %rcx, %r9, %rax, %r10

    /* Restore callee-saved registers */
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx

    vzeroupper
    ret

.size mm3, .-mm3
