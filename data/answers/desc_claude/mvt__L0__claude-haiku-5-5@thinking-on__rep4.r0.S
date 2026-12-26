    .text
    .globl  mvt
    .type   mvt, @function

# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
# Only caller-saved registers are used (rax, rcx, rdx, rsi, rdi, r8-r11),
# so no callee-saved registers need to be preserved.
#
# Loop 1 (x1): scalar, accumulates into x1[i] in the same order as the C code.
# Loop 2 (x2): for each j, x2[i] += A[j*n+i] * y_2[j] for all i, vectorized
#              over i with SSE2 (2 doubles per step). Each x2[i] receives its
#              updates in increasing j order, matching the C code exactly.

mvt:
    test    %rdi, %rdi
    jle     .Ldone                  # defensive: n <= 0 does nothing

    # ---------------- Loop 1: x1[i] += sum_j A[i*n+j] * y_1[j] ----------------
    xor     %r10, %r10              # i = 0
    mov     %r9, %rax               # rax = pointer to row i of A
.L1_i:
    cmp     %rdi, %r10
    jge     .L1_done
    movsd   (%rsi,%r10,8), %xmm0    # acc = x1[i]
    xor     %r11, %r11              # j = 0
.L1_j:
    cmp     %rdi, %r11
    jge     .L1_jend
    movsd   (%rax,%r11,8), %xmm1    # A[i*n + j]
    mulsd   (%rcx,%r11,8), %xmm1    # * y_1[j]
    addsd   %xmm1, %xmm0            # acc += product
    inc     %r11
    jmp     .L1_j
.L1_jend:
    movsd   %xmm0, (%rsi,%r10,8)    # x1[i] = acc
    lea     (%rax,%rdi,8), %rax     # next row of A
    inc     %r10
    jmp     .L1_i
.L1_done:

    # ---------------- Loop 2: x2[i] += A[j*n+i] * y_2[j] ----------------
    # rcx is free now (y_1 no longer needed); use it as the even-count limit.
    mov     %rdi, %rcx
    and     $-2, %rcx               # rcx = n & ~1 (vector loop bound)

    xor     %r10, %r10              # j = 0
    mov     %r9, %rax               # rax = pointer to row j of A
.L2_j:
    cmp     %rdi, %r10
    jge     .L2_done
    movsd   (%r8,%r10,8), %xmm0     # y_2[j]
    unpcklpd %xmm0, %xmm0           # broadcast y_2[j] to both lanes

    xor     %r11, %r11              # i = 0
.L2_iv:
    cmp     %rcx, %r11
    jge     .L2_itail
    movupd  (%rax,%r11,8), %xmm1    # A[j*n + i .. i+1]
    mulpd   %xmm0, %xmm1            # * y_2[j]
    movupd  (%rdx,%r11,8), %xmm2    # x2[i .. i+1]
    addpd   %xmm1, %xmm2            # x2 += product
    movupd  %xmm2, (%rdx,%r11,8)
    add     $2, %r11
    jmp     .L2_iv
.L2_itail:
    cmp     %rdi, %r11
    jge     .L2_jnext
    movsd   (%rax,%r11,8), %xmm1    # A[j*n + i]
    mulsd   %xmm0, %xmm1            # * y_2[j]
    addsd   (%rdx,%r11,8), %xmm1    # + x2[i]
    movsd   %xmm1, (%rdx,%r11,8)
    inc     %r11
    jmp     .L2_itail
.L2_jnext:
    lea     (%rax,%rdi,8), %rax     # next row of A
    inc     %r10
    jmp     .L2_j
.L2_done:

.Ldone:
    ret

    .size   mvt, .-mvt

    .section .note.GNU-stack,"",@progbits
