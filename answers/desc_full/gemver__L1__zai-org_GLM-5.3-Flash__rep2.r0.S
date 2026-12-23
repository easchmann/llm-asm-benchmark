# void gemver(long n, double alpha, double beta, double *A, const double *u1,
#             const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# System V ABI:
#   %rdi = n, %xmm0 = alpha, %xmm1 = beta, %rsi = A, %rdx = u1, %rcx = v1,
#   %r8  = u2, %r9 = v2, stack args: w, x, y, z
#
# AT&T syntax, GNU assembler.

    .text
    .globl  gemver
    .type   gemver, @function
    .p2align 4
gemver:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # callee-saved register plan:
    #   %rbx = n, %r12 = A, %r14 = v1, %r15 = v2
    #   (phase 1 only) %rdx = u1, %r8 = u2
    # stack frame: w = 16(%rbp), x = 24(%rbp), y = 32(%rbp), z = 40(%rbp)
    mov     %rdi, %rbx
    mov     %rsi, %r12
    mov     %rcx, %r14
    mov     %r9,  %r15

# ------------------------------------------------------------------
# Phase 1:  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
# Row-major: row i of A is contiguous -> vectorize over j (4 doubles/iter)
# ------------------------------------------------------------------
    mov     %r12, %rsi              # %rsi = pointer to current row of A
    xor     %r13d, %r13d            # i = 0
.Lp1_row:
    cmp     %rbx, %r13
    jge     .Lp1_done
    vbroadcastsd (%rdx,%r13,8), %ymm2   # u1[i]
    vbroadcastsd (%r8,%r13,8),  %ymm3   # u2[i]
    mov     %r14, %rcx              # %rcx = running ptr into v1
    mov     %r15, %r9               # %r9  = running ptr into v2
    mov     %rbx, %rdi              # j counter
.Lp1_vec:
    cmp     $4, %rdi
    jl      .Lp1_tail
    vmovupd (%rsi), %ymm4
    vfmadd231pd (%rcx), %ymm2, %ymm4    # A + u1[i]*v1[j]
    vfmadd231pd (%r9),  %ymm3, %ymm4    #     + u2[i]*v2[j]
    vmovupd %ymm4, (%rsi)
    add     $32, %rcx
    add     $32, %r9
    add     $32, %rsi
    sub     $4, %rdi
    jmp     .Lp1_vec
.Lp1_tail:
    test    %rdi, %rdi
    jle     .Lp1_next
    movsd   (%rcx), %xmm4
    mulsd   %xmm2, %xmm4
    movsd   (%r9),  %xmm5
    mulsd   %xmm3,  %xmm5
    addsd   %xmm5,  %xmm4
    addsd   (%rsi), %xmm4
    movsd   %xmm4,  (%rsi)
    add     $8, %rcx
    add     $8, %r9
    add     $8, %rsi
    dec     %rdi
    jmp     .Lp1_tail
.Lp1_next:
    inc     %r13
    jmp     .Lp1_row                # %rsi now already points at next row
.Lp1_done:

# ------------------------------------------------------------------
# Phase 2:  x[i] += beta * sum_j A[j][i]*y[j]
# Loop reordering: for each j (a contiguous row of A), add
# beta*y[j]*A[j][i] into x[i] for all i.  Same total sum per x[i],
# since every (j,i) pair is touched exactly once and no x value is
# needed to compute another.  Finally x[i] += z[i].
# ------------------------------------------------------------------
    mov     24(%rbp), %rdx          # %rdx = x base
    mov     32(%rbp), %rcx          # %rcx = y base
    mov     %r12, %rsi              # %rsi = pointer to current row of A
    xor     %r13d, %r13d            # j = 0
.Lp2_row:
    cmp     %rbx, %r13
    jge     .Lp2_done
    movsd   (%rcx,%r13,8), %xmm2    # y[j]
    mulsd   %xmm1, %xmm2            # beta * y[j]
    vbroadcastsd %xmm2, %ymm2
    mov     %rbx, %rdi              # i counter
    mov     %rdx, %r9               # %r9 = running ptr into x
.Lp2_vec:
    cmp     $4, %rdi
    jl      .Lp2_tail
    vmovupd (%r9), %ymm4
    vfmadd231pd (%rsi), %ymm2, %ymm4    # x[i:i+3] += t * A[j][i:i+3]
    vmovupd %ymm4, (%r9)
    add     $32, %r9
    add     $32, %rsi
    sub     $4, %rdi
    jmp     .Lp2_vec
.Lp2_tail:
    test    %rdi, %rdi
    jle     .Lp2_next
    movsd   (%r9),  %xmm4
    movsd   (%rsi), %xmm5
    mulsd   %xmm2,  %xmm5
    addsd   %xmm5,  %xmm4
    movsd   %xmm4,  (%r9)
    add     $8, %r9
    add     $8, %rsi
    dec     %rdi
    jmp     .Lp2_tail
.Lp2_next:
    inc     %r13
    jmp     .Lp2_row                # %rsi now already points at next row
.Lp2_done:
    # x[i] += z[i]
    mov     40(%rbp), %r10          # %r10 = z base
    mov     %rbx, %rdi
    mov     %rdx, %r9
.Lp2z_vec:
    cmp     $4, %rdi
    jl      .Lp2z_tail
    vmovupd (%r9), %ymm4
    vaddpd  (%r10), %ymm4, %ymm4
    vmovupd %ymm4, (%r9)
    add     $32, %r9
    add     $32, %r10
    sub     $4, %rdi
    jmp     .Lp2z_vec
.Lp2z_tail:
    test    %rdi, %rdi
    jle     .Lp2z_done
    movsd   (%r10), %xmm4
    addsd   (%r9),  %xmm4
    movsd   %xmm4,  (%r9)
    add     $8, %r9
    add     $8, %r10
    dec     %rdi
    jmp     .Lp2z_tail
.Lp2z_done:

# ------------------------------------------------------------------
# Phase 3:  w[i] += alpha * sum_j A[i][j]*x[j]
# Rows of A contiguous -> 4-wide dot product with x, then horizontal
# reduction.  Uses the final (z-updated) x.
# ------------------------------------------------------------------
    mov     16(%rbp), %r8           # %r8 = w base
    mov     %r12, %rsi              # %rsi = pointer to current row of A
    xor     %r13d, %r13d            # i = 0
.Lp3_row:
    cmp     %rbx, %r13
    jge     .Lp3_done
    movsd   (%r8,%r13,8), %xmm3     # w[i]
    vxorpd  %ymm4, %ymm4, %ymm4     # accumulator = 0
    mov     %rdx, %r10              # %r10 = running ptr into x
    mov     %rbx, %rdi              # j counter
.Lp3_vec:
    cmp     $4, %rdi
    jl      .Lp3_tail
    vmovupd (%rsi), %ymm5
    vfmadd231pd (%r10), %ymm5, %ymm4
    add     $32, %rsi
    add     $32, %r10
    sub     $4, %rdi
    jmp     .Lp3_vec
.Lp3_tail:
    test    %rdi, %rdi
    jle     .Lp3_sum
    movsd   (%rsi), %xmm5
    mulsd   (%r10), %xmm5
    addsd   %xmm5,  %xmm4           # adds into lane 0 of %ymm4
    add     $8, %rsi
    add     $8, %r10
    dec     %rdi
    jmp     .Lp3_tail
.Lp3_sum:
    # horizontal sum of the 4 accumulator lanes
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm4, %xmm5, %xmm5     # {a0+a2, a1+a3}
    vunpckhpd %xmm5, %xmm5, %xmm6   # both lanes = a1+a3
    vaddsd  %xmm6, %xmm5, %xmm5     # a0+a1+a2+a3
    mulsd   %xmm0, %xmm5            # * alpha
    addsd   %xmm5, %xmm3
    movsd   %xmm3, (%r8,%r13,8)
    inc     %r13
    jmp     .Lp3_row                # %rsi now already points at next row
.Lp3_done:

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   gemver, .-gemver
