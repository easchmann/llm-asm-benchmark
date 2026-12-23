/* bicg.S - x86-64 implementation of bicg kernel */
/* Computes s = A^T * r and q = A * p */
/* A is n x m row-major, s length m, q length n, p length m, r length n */

.section .text
.balign 16
.globl bicg
.type bicg, @function

bicg:
    .cfi_startproc

    /* Load 7th argument (r) from stack before pushing callee-saved regs */
    mov     8(%rsp), %r10           # r = 7th argument

    /* Save callee-saved register r12 (used for m4) */
    push    %r12
    .cfi_adjust_cfa_offset 8
    .cfi_offset %r12, -8

    /* rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, r10 = r */

    /* Compute m4 = m & ~3 (largest multiple of 4 <= m) */
    mov     %rdi, %r12
    and     $~3, %r12               # r12 = m4

    /* Zero output vector s (length m) */
    vxorpd  %ymm0, %ymm0, %ymm0     # ymm0 = 0
    xor     %rax, %rax              # index = 0

.zero_vec_loop:
    cmp     %rax, %r12
    jge     .zero_vec_done
    vmovupd %ymm0, (%rcx, %rax, 8)  # store 4 zeros
    add     $4, %rax
    jmp     .zero_vec_loop
.zero_vec_done:

    /* Scalar remainder for zeroing */
    cmp     %rax, %rdi
    jge     .zero_done
.zero_scalar_loop:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx, %rax, 8)
    inc     %rax
    cmp     %rax, %rdi
    jl      .zero_scalar_loop
.zero_done:

    /* Main row loop: for each row i = 0..n-1 */
    xor     %r11, %r11              # i = 0
    /* rdx holds current row pointer, initially A */

.row_loop:
    cmp     %r11, %rsi
    jge     .row_loop_end

    /* Broadcast r[i] to ymm1 */
    vmovsd  (%r10, %r11, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    /* Accumulators for q[i] */
    vxorpd  %ymm0, %ymm0, %ymm0     # vector part
    vxorpd  %xmm7, %xmm7, %xmm7     # scalar part (xmm7)

    xor     %rax, %rax              # column index j

.vec_loop:
    cmp     %rax, %r12
    jge     .vec_loop_end

    /* Load 4 elements of current row */
    vmovupd (%rdx, %rax, 8), %ymm2
    /* Load 4 elements of p */
    vmovupd (%r9, %rax, 8), %ymm3

    /* qacc_vec += row * p */
    vmulpd  %ymm2, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    /* Load 4 elements of s */
    vmovupd (%rcx, %rax, 8), %ymm4
    /* s += r_i * row */
    vmulpd  %ymm2, %ymm1, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    /* Store updated s */
    vmovupd %ymm4, (%rcx, %rax, 8)

    add     $4, %rax
    jmp     .vec_loop
.vec_loop_end:

    /* Scalar remainder for columns */
    cmp     %rax, %rdi
    jge     .scalar_loop_end
.scalar_loop:
    vmovsd  (%rdx, %rax, 8), %xmm2      # row_val
    vmovsd  (%r9, %rax, 8), %xmm3       # p_val
    vmulsd  %xmm2, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm7, %xmm7         # qacc_scalar += row_val * p_val

    vmovsd  (%rcx, %rax, 8), %xmm3      # s_val
    vmulsd  %xmm1, %xmm2, %xmm4         # r_i * row_val (xmm1 is low 64 of ymm1)
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx, %rax, 8)      # store updated s_val

    inc     %rax
    cmp     %rax, %rdi
    jl      .scalar_loop
.scalar_loop_end:

    /* Horizontal sum of ymm0 (4 doubles) */
    vextractf128 $1, %ymm0, %xmm1       # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0         # add low and high
    vhaddpd %xmm0, %xmm0, %xmm0         # sum of two doubles
    /* Add scalar remainder */
    vaddsd  %xmm7, %xmm0, %xmm0
    /* Store q[i] */
    vmovsd  %xmm0, (%r8, %r11, 8)

    /* Advance row pointer: rdx += m * 8 */
    mov     %rdi, %rax
    shl     $3, %rax                    # m * 8
    add     %rax, %rdx

    inc     %r11
    jmp     .row_loop
.row_loop_end:

    /* Restore callee-saved register and return */
    pop     %r12
    .cfi_adjust_cfa_offset -8
    ret

    .cfi_endproc
.size bicg, .-bicg
