# bicg: q = A * p  and  s = A^T * r
#
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# A is n x m, row-major: A[i][j] = A[i*m + j]
#
# System V AMD64 arguments:
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rbp+16] = r
#
# Strategy: one pass over the rows of A.  For row i:
#   - accumulate q[i] = dot(A_row_i, p) in four ymm accumulators
#   - simultaneously update s[j] += A_row_i[j] * r[i]
# Remainders are handled with 4-double blocks and a scalar tail.

    .text
    .globl  bicg
    .type   bicg, @function
    .p2align 4
bicg:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # keep arguments in registers (7th argument is on the stack)
    mov     %rdi, %r13              # r13 = m
    mov     %r9,  %rbx              # rbx = p  (base, reset every row)
    mov     %rcx, %r12              # r12 = s  (base, shared by all rows)
    mov     %rdx, %r14              # r14 = A  (advances one row per iteration)
    mov     %r8,  %r15              # r15 = q
    mov     16(%rbp), %rcx          # rcx = r

    # ------------------------------------------------------------------
    # zero s[0..m)
    # ------------------------------------------------------------------
    mov     %r13, %rax
    and     $-4, %rax               # doubles covered by full 4-blocks
    lea     (%r12, %rax, 8), %r11   # end of the full 4-blocks
    mov     %r12, %r10
    vpxor   %xmm0, %xmm0, %xmm0
.Ls_zero_blocks:
    cmp     %r11, %r10
    jae     .Ls_zero_tail
    vmovupd %ymm0, (%r10)
    add     $32, %r10
    jmp     .Ls_zero_blocks
.Ls_zero_tail:
    lea     (%r12, %r13, 8), %r11   # end of s
.Ls_zero_scalars:
    cmp     %r11, %r10
    jae     .Ls_zero_done
    vmovsd  %xmm0, (%r10)
    add     $8, %r10
    jmp     .Ls_zero_scalars
.Ls_zero_done:

    # ------------------------------------------------------------------
    # main loop over the n rows of A
    # ------------------------------------------------------------------
.Lrow:
    vbroadcastsd (%rcx), %ymm4      # ymm4 = r[i]

    mov     %r12, %r8               # s cursor (this row)
    mov     %rbx, %r9               # p cursor
    mov     %r14, %rdx              # A row cursor

    vpxor   %xmm0,  %xmm0,  %xmm0   # dot accumulators for q[i]
    vpxor   %xmm1,  %xmm1,  %xmm1
    vpxor   %xmm2,  %xmm2,  %xmm2
    vpxor   %xmm3,  %xmm3,  %xmm3
    vpxor   %xmm10, %xmm10, %xmm10  # scalar accumulator (tail)

    # ---- full 16-double blocks of the row ------------------------------
    mov     %r13, %rax
    and     $-16, %rax
    je      .Lmid
    lea     (%rdx, %rax, 8), %r11
    .p2align 4
.Lrow_16:
    vmovupd (%rdx), %ymm5
    vmovupd (%r9),  %ymm6
    vmulpd  %ymm6, %ymm5, %ymm8     # A[j..j+3] * p[j..j+3]
    vaddpd  %ymm8, %ymm0, %ymm0
    vmulpd  %ymm4, %ymm5, %ymm5     # A[j..j+3] * r[i]
    vmovupd (%r8),  %ymm7
    vaddpd  %ymm5, %ymm7, %ymm7
    vmovupd %ymm7, (%r8)

    vmovupd 32(%rdx), %ymm5
    vmovupd 32(%r9),  %ymm6
    vmulpd  %ymm6, %ymm5, %ymm8
    vaddpd  %ymm8, %ymm1, %ymm1
    vmulpd  %ymm4, %ymm5, %ymm5
    vmovupd 32(%r8),  %ymm7
    vaddpd  %ymm5, %ymm7, %ymm7
    vmovupd %ymm7, 32(%r8)

    vmovupd 64(%rdx), %ymm5
    vmovupd 64(%r9),  %ymm6
    vmulpd  %ymm6, %ymm5, %ymm8
    vaddpd  %ymm8, %ymm2, %ymm2
    vmulpd  %ymm4, %ymm5, %ymm5
    vmovupd 64(%r8),  %ymm7
    vaddpd  %ymm5, %ymm7, %ymm7
    vmovupd %ymm7, 64(%r8)

    vmovupd 96(%rdx), %ymm5
    vmovupd 96(%r9),  %ymm6
    vmulpd  %ymm6, %ymm5, %ymm8
    vaddpd  %ymm8, %ymm3, %ymm3
    vmulpd  %ymm4, %ymm5, %ymm5
    vmovupd 96(%r8),  %ymm7
    vaddpd  %ymm5, %ymm7, %ymm7
    vmovupd %ymm7, 96(%r8)

    add     $128, %rdx
    add     $128, %r8
    add     $128, %r9
    cmp     %r11, %rdx
    jb      .Lrow_16

    # ---- remaining full 4-double blocks --------------------------------
.Lmid:
    mov     %r13, %rax
    and     $-4, %rax
    lea     (%r14, %rax, 8), %r11
.Lrow_4:
    cmp     %r11, %rdx
    jae     .Ltail
    vmovupd (%rdx), %ymm5
    vmovupd (%r9),  %ymm6
    vmulpd  %ymm6, %ymm5, %ymm8
    vaddpd  %ymm8, %ymm0, %ymm0
    vmulpd  %ymm4, %ymm5, %ymm5
    vmovupd (%r8),  %ymm7
    vaddpd  %ymm5, %ymm7, %ymm7
    vmovupd %ymm7, (%r8)
    add     $32, %rdx
    add     $32, %r8
    add     $32, %r9
    jmp     .Lrow_4

    # ---- scalar tail (m % 4 elements) -----------------------------------
.Ltail:
    lea     (%r14, %r13, 8), %r11
.Ltail_loop:
    cmp     %r11, %rdx
    jae     .Ldot_done
    vmovsd  (%rdx), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm7     # A[i][j] * r[i]
    vmovsd  (%r8),  %xmm6
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, (%r8)            # s[j] += ...
    vmovsd  (%r9),  %xmm8
    vmulsd  %xmm5, %xmm8, %xmm8     # A[i][j] * p[j]
    vaddsd  %xmm8, %xmm10, %xmm10
    add     $8, %rdx
    add     $8, %r8
    add     $8, %r9
    jmp     .Ltail_loop

    # ---- reduce accumulators, store q[i], advance to next row -----------
.Ldot_done:
    vaddpd  %ymm0, %ymm1, %ymm5
    vaddpd  %ymm2, %ymm3, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm5
    vextractf128 $1, %ymm5, %xmm6
    vaddpd  %xmm6, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5
    vaddsd  %xmm10, %xmm5, %xmm5
    vmovsd  %xmm5, (%r15)           # q[i]

    lea     (%r14, %r13, 8), %r14   # next row of A (advance m doubles)
    add     $8, %r15
    add     $8, %rcx
    dec     %rsi
    jnz     .Lrow

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
