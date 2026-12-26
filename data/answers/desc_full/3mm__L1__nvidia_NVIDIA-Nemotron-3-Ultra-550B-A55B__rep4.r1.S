/* mm3.S - Triple matrix multiplication using AVX2
 * Computes:
 *   E = A * B        (ni x nk * nk x nj)
 *   F = C * D        (nj x nm * nm x nl)
 *   G = E * F        (ni x nj * nj x nl)
 * All matrices row-major. E, F may be used as scratch; G is output.
 */

.section .text
.globl mm3
.type mm3, @function
mm3:
    /* Save register arguments into callee-saved registers */
    mov %rdi, %r12       # ni
    mov %rsi, %r13       # nj
    mov %rdx, %r14       # nk
    mov %rcx, %r15       # nl
    mov %r8, %rbx        # nm
    mov %r9, %r10        # E

    /* Load stack arguments */
    mov 8(%rsp), %r11    # A
    mov 16(%rsp), %r8    # B
    mov 24(%rsp), %r9    # F
    mov 32(%rsp), %rsi   # C
    mov 40(%rsp), %rdi   # D
    mov 48(%rsp), %rax   # G

    /* Save callee-saved registers */
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    /* ==================== First multiplication: E = A * B ====================
     * ni = r12, nj = r13, nk = r14
     * A = r11, B = r8, E = r10
     * Temporaries: rbp=i, rdx=k, rcx=j, rsi=rowA, rdi=rowE, rax=rowB, r9=vec_limit
     */
    /* Save pointers that will be overwritten */
    push %rax            # G
    push %rsi            # C
    push %rdi            # D
    push %r9             # F

    xor %rbp, %rbp                    # i = 0
loop_i1:
    cmp %r12, %rbp
    jge end_i1

    /* rowA = A + i*nk */
    mov %rbp, %rsi
    imul %r14, %rsi
    add %r11, %rsi

    /* rowE = E + i*nj */
    mov %rbp, %rdi
    imul %r13, %rdi
    add %r10, %rdi

    /* Zero rowE */
    vxorpd %ymm0, %ymm0, %ymm0
    xor %rcx, %rcx
    mov %r13, %r9
    and $~3, %r9
zero_vec1:
    cmp %r9, %rcx
    jge zero_scalar1
    vmovupd %ymm0, (%rdi,%rcx,8)
    add $4, %rcx
    jmp zero_vec1
zero_scalar1:
    cmp %r13, %rcx
    jge zero_done1
    vmovsd %xmm0, (%rdi,%rcx,8)
    inc %rcx
    jmp zero_scalar1
zero_done1:

    xor %rdx, %rdx                    # k = 0
loop_k1:
    cmp %r14, %rdx
    jge end_k1

    /* a = rowA[k] broadcast to ymm0 */
    vmovsd (%rsi,%rdx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* rowB = B + k*nj */
    mov %rdx, %rax
    imul %r13, %rax
    add %r8, %rax

    xor %rcx, %rcx                    # j = 0
    mov %r13, %r9
    and $~3, %r9
loop_j1_vec:
    cmp %r9, %rcx
    jge loop_j1_scalar
    vmovupd (%rax,%rcx,8), %ymm1
    vmovupd (%rdi,%rcx,8), %ymm2
    vmulpd %ymm1, %ymm0, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%rcx,8)
    add $4, %rcx
    jmp loop_j1_vec
loop_j1_scalar:
    cmp %r13, %rcx
    jge end_j1
    vmovsd (%rax,%rcx,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rdi,%rcx,8), %xmm1, %xmm1
    vmovsd %xmm1, (%rdi,%rcx,8)
    inc %rcx
    jmp loop_j1_scalar
end_j1:
    inc %rdx
    jmp loop_k1
end_k1:
    inc %rbp
    jmp loop_i1
end_i1:

    /* Restore saved pointers */
    pop %r9             # F
    pop %rdi            # D
    pop %rsi            # C
    pop %rax            # G

    /* ==================== Second multiplication: F = C * D ====================
     * nj = r13, nm = rbx, nl = r15
     * C = rsi, D = rdi, F = r9
     * Save registers needed later: G, E, A, B
     */
    push %rax           # G
    push %r10           # E
    push %r11           # A
    push %r8            # B

    /* Temporaries: rax=rowC, r10=rowF, r11=rowD, r8=vec_limit */
    xor %rbp, %rbp                    # i = 0
loop_i2:
    cmp %r13, %rbp
    jge end_i2

    /* rowC = C + i*nm */
    mov %rbp, %rax
    imul %rbx, %rax
    add %rsi, %rax

    /* rowF = F + i*nl */
    mov %rbp, %r10
    imul %r15, %r10
    add %r9, %r10

    /* Zero rowF */
    vxorpd %ymm0, %ymm0, %ymm0
    xor %rcx, %rcx
    mov %r15, %r8
    and $~3, %r8
zero_vec2:
    cmp %r8, %rcx
    jge zero_scalar2
    vmovupd %ymm0, (%r10,%rcx,8)
    add $4, %rcx
    jmp zero_vec2
zero_scalar2:
    cmp %r15, %rcx
    jge zero_done2
    vmovsd %xmm0, (%r10,%rcx,8)
    inc %rcx
    jmp zero_scalar2
zero_done2:

    xor %rdx, %rdx                    # k = 0
loop_k2:
    cmp %rbx, %rdx
    jge end_k2

    /* c = rowC[k] broadcast */
    vmovsd (%rax,%rdx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* rowD = D + k*nl */
    mov %rdx, %r11
    imul %r15, %r11
    add %rdi, %r11

    xor %rcx, %rcx                    # j = 0
    mov %r15, %r8
    and $~3, %r8
loop_j2_vec:
    cmp %r8, %rcx
    jge loop_j2_scalar
    vmovupd (%r11,%rcx,8), %ymm1
    vmovupd (%r10,%rcx,8), %ymm2
    vmulpd %ymm1, %ymm0, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r10,%rcx,8)
    add $4, %rcx
    jmp loop_j2_vec
loop_j2_scalar:
    cmp %r15, %rcx
    jge end_j2
    vmovsd (%r11,%rcx,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%r10,%rcx,8), %xmm1, %xmm1
    vmovsd %xmm1, (%r10,%rcx,8)
    inc %rcx
    jmp loop_j2_scalar
end_j2:
    inc %rdx
    jmp loop_k2
end_k2:
    inc %rbp
    jmp loop_i2
end_i2:

    /* Restore saved registers */
    pop %r8             # B
    pop %r11            # A
    pop %r10            # E
    pop %rax            # G

    /* ==================== Third multiplication: G = E * F ====================
     * ni = r12, nj = r13, nl = r15
     * E = r10, F = r9, G = rax
     * Temporaries: rsi=rowE, rdi=rowG, rax=rowF, r11=G_base, r8=vec_limit
     */
    mov %rax, %r11                    # save G base in r11

    xor %rbp, %rbp                    # i = 0
loop_i3:
    cmp %r12, %rbp
    jge end_i3

    /* rowE = E + i*nj */
    mov %rbp, %rsi
    imul %r13, %rsi
    add %r10, %rsi

    /* rowG = G + i*nl */
    mov %rbp, %rdi
    imul %r15, %rdi
    add %r11, %rdi

    /* Zero rowG */
    vxorpd %ymm0, %ymm0, %ymm0
    xor %rcx, %rcx
    mov %r15, %r8
    and $~3, %r8
zero_vec3:
    cmp %r8, %rcx
    jge zero_scalar3
    vmovupd %ymm0, (%rdi,%rcx,8)
    add $4, %rcx
    jmp zero_vec3
zero_scalar3:
    cmp %r15, %rcx
    jge zero_done3
    vmovsd %xmm0, (%rdi,%rcx,8)
    inc %rcx
    jmp zero_scalar3
zero_done3:

    xor %rdx, %rdx                    # k = 0
loop_k3:
    cmp %r13, %rdx
    jge end_k3

    /* e = rowE[k] broadcast */
    vmovsd (%rsi,%rdx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* rowF = F + k*nl */
    mov %rdx, %rax
    imul %r15, %rax
    add %r9, %rax

    xor %rcx, %rcx                    # j = 0
    mov %r15, %r8
    and $~3, %r8
loop_j3_vec:
    cmp %r8, %rcx
    jge loop_j3_scalar
    vmovupd (%rax,%rcx,8), %ymm1
    vmovupd (%rdi,%rcx,8), %ymm2
    vmulpd %ymm1, %ymm0, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%rcx,8)
    add $4, %rcx
    jmp loop_j3_vec
loop_j3_scalar:
    cmp %r15, %rcx
    jge end_j3
    vmovsd (%rax,%rcx,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rdi,%rcx,8), %xmm1, %xmm1
    vmovsd %xmm1, (%rdi,%rcx,8)
    inc %rcx
    jmp loop_j3_scalar
end_j3:
    inc %rdx
    jmp loop_k3
end_k3:
    inc %rbp
    jmp loop_i3
end_i3:

    /* Restore callee-saved registers and return */
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size mm3, .-mm3
