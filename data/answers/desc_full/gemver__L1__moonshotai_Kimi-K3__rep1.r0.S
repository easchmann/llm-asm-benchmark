    .text
    .globl gemver
    .type gemver, @function
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
# rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = u1, rcx = v1,
# r8 = u2, r9 = v2, stack: w, x, y, z
gemver:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov 48(%rsp), %r10          # w
    mov 56(%rsp), %r11          # x
    mov 64(%rsp), %r12          # y
    mov 72(%rsp), %r13          # z

    # ---- Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ----
    xor %ebx, %ebx              # i = 0
.Lp1_i:
    vbroadcastsd (%rdx,%rbx,8), %ymm2   # u1[i]
    vbroadcastsd (%r8,%rbx,8), %ymm3    # u2[i]
    mov %rbx, %rax
    imul %rdi, %rax
    lea (%rsi,%rax,8), %r15     # &A[i][0]
    xor %r14d, %r14d            # j = 0
.Lp1_j4:
    lea 4(%r14), %rax
    cmp %rdi, %rax
    jg .Lp1_tail
    vmovupd (%r15,%r14,8), %ymm4
    vmovupd (%rcx,%r14,8), %ymm5
    vmulpd %ymm2, %ymm5, %ymm5  # u1[i]*v1[j]
    vmovupd (%r9,%r14,8), %ymm6
    vmulpd %ymm3, %ymm6, %ymm6  # u2[i]*v2[j]
    vaddpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm6, %ymm4, %ymm4
    vmovupd %ymm4, (%r15,%r14,8)
    add $4, %r14
    jmp .Lp1_j4
.Lp1_tail:
    cmp %rdi, %r14
    jge .Lp1_next
    movsd (%r15,%r14,8), %xmm4
    movsd (%rcx,%r14,8), %xmm5
    mulsd %xmm2, %xmm5
    movsd (%r9,%r14,8), %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm5, %xmm4
    addsd %xmm6, %xmm4
    movsd %xmm4, (%r15,%r14,8)
    inc %r14
    jmp .Lp1_tail
.Lp1_next:
    inc %rbx
    cmp %rdi, %rbx
    jl .Lp1_i

    # broadcast beta to all 4 lanes of ymm1
    vunpcklpd %xmm1, %xmm1, %xmm1
    vinsertf128 $1, %xmm1, %ymm1, %ymm1

    # ---- x[i] += z[i] (part of phase 3, order-independent) ----
    xor %ebx, %ebx
.Lp3_4:
    lea 4(%rbx), %rax
    cmp %rdi, %rax
    jg .Lp3_tail
    vmovupd (%r11,%rbx,8), %ymm4
    vaddpd (%r13,%rbx,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rbx,8)
    add $4, %rbx
    jmp .Lp3_4
.Lp3_tail:
    cmp %rdi, %rbx
    jge .Lp3_done
    movsd (%r11,%rbx,8), %xmm4
    addsd (%r13,%rbx,8), %xmm4
    movsd %xmm4, (%r11,%rbx,8)
    inc %rbx
    jmp .Lp3_tail
.Lp3_done:

    # ---- Phase 2: x[i] += beta * sum_j A[j][i]*y[j] ----
    xor %ebx, %ebx              # j = 0
.Lp2_j:
    vbroadcastsd (%r12,%rbx,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2  # beta*y[j]
    mov %rbx, %rax
    imul %rdi, %rax
    lea (%rsi,%rax,8), %r15     # &A[j][0]
    xor %r14d, %r14d            # i = 0
.Lp2_i4:
    lea 4(%r14), %rax
    cmp %rdi, %rax
    jg .Lp2_tail
    vmovupd (%r11,%r14,8), %ymm4
    vmovupd (%r15,%r14,8), %ymm5
    vmulpd %ymm2, %ymm5, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%r14,8)
    add $4, %r14
    jmp .Lp2_i4
.Lp2_tail:
    cmp %rdi, %r14
    jge .Lp2_next
    movsd (%r11,%r14,8), %xmm4
    movsd (%r15,%r14,8), %xmm5
    mulsd %xmm2, %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm4, (%r11,%r14,8)
    inc %r14
    jmp .Lp2_tail
.Lp2_next:
    inc %rbx
    cmp %rdi, %rbx
    jl .Lp2_j

    # ---- Phase 4: w[i] += alpha * sum_j A[i][j]*x[j] ----
    xor %ebx, %ebx              # i = 0
.Lp4_i:
    mov %rbx, %rax
    imul %rdi, %rax
    lea (%rsi,%rax,8), %r15     # &A[i][0]
    vxorpd %ymm2, %ymm2, %ymm2  # accumulator
    xor %r14d, %r14d            # j = 0
.Lp4_j4:
    lea 4(%r14), %rax
    cmp %rdi, %rax
    jg .Lp4_tailvec
    vmovupd (%r15,%r14,8), %ymm4
    vmovupd (%r11,%r14,8), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2
    add $4, %r14
    jmp .Lp4_j4
.Lp4_tailvec:
    # horizontal sum of ymm2 into low of xmm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
.Lp4_tail:
    cmp %rdi, %r14
    jge .Lp4_fin
    movsd (%r15,%r14,8), %xmm4
    mulsd (%r11,%r14,8), %xmm4
    addsd %xmm4, %xmm2
    inc %r14
    jmp .Lp4_tail
.Lp4_fin:
    mulsd %xmm0, %xmm2          # alpha * sum
    movsd (%r10,%rbx,8), %xmm4
    addsd %xmm4, %xmm2
    movsd %xmm2, (%r10,%rbx,8)
    inc %rbx
    cmp %rdi, %rbx
    jl .Lp4_i

    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
