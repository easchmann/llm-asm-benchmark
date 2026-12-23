# =============================================================================
# syrk.S
#
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# System V argument registers:
#   %rdi = n, %rsi = m, %xmm0 = alpha, %xmm1 = beta, %rdx = C, %rcx = A
#
# C is n x n, A is n x m, both row-major.  For j <= i:
#     C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k]
# Entries above the diagonal are left untouched.
#
# GNU assembler, AT&T syntax, x86-64 System V (Linux).
# AVX (256-bit) only - no AVX-512, no function calls.
#
# Register map:
#   %rbx  n              %rbp  m            %r12  C base     %r13  A base
#   %r14  i              %r15  &A[i][0]     %r10  &C[i][j]
#   %r8   &A[j][0]  (column cursor; advances exactly one row of A per column)
#   %r9   column counter (i+1 down to 0)
#   %rax  moving pointer into row i of A    %rcx  loop counters
#   %ymm0 dot-product accumulator, %ymm4/%ymm5 temps, %xmm6 temp
#   stack: 0(alpha) 8(beta)
#
# For every row i, columns j = 0..i are processed one at a time.  For each
# column j the cursor starts at &A[j][0] and is advanced by 8*m bytes total
# (vector blocks of 32 bytes plus 8 bytes per tail element), which leaves it
# exactly at &A[j+1][0] for the next column.
# =============================================================================

    .text
    .globl  syrk
    .type   syrk, @function
    .p2align 4
syrk:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $32, %rsp

    vmovsd  %xmm0, (%rsp)           # alpha
    vmovsd  %xmm1, 8(%rsp)          # beta

    mov     %rdi, %rbx              # n
    mov     %rsi, %rbp              # m
    mov     %rdx, %r12              # C base      (5th argument)
    mov     %rcx, %r13              # A base      (6th argument)
    xor     %r14, %r14              # i = 0

.Lrow_loop:
    cmp     %rbx, %r14              # i < n ?
    jge     .Ldone

    # ---- r15 = &A[i][0] = A + i*m ----
    mov     %r14, %rax
    imul    %rbp, %rax
    lea     (%r13,%rax,8), %r15

    # ---- r10 = &C[i][0] = C + i*n ----
    mov     %r14, %rax
    imul    %rbx, %rax
    lea     (%r12,%rax,8), %r10

    # ---- r8 = &A[0][0], column cursor for j = 0 ----
    mov     %r13, %r8

    lea     1(%r14), %r9            # number of columns to compute = i+1

.Lcol_loop:
    test    %r9, %r9
    jz      .Lnext_row

    vpxor   %xmm0, %xmm0, %xmm0     # accumulator = 0 (zero-extends to ymm0)

    mov     %r15, %rax              # pa = &A[i][0]
    mov     %rbp, %rcx
    shr     $2, %rcx                # number of 4-element k blocks
    jz      .Lktail
.Lkvec:
    vmovupd (%rax), %ymm4           # a = A[i][k..k+3]
    add     $32, %rax
    vmulpd  (%r8), %ymm4, %ymm5     # a * A[j][k..k+3]
    vaddpd  %ymm5, %ymm0, %ymm0
    add     $32, %r8
    dec     %rcx
    jnz     .Lkvec

.Lktail:
    mov     %rbp, %rcx
    and     $3, %rcx                # m & 3 remaining k values
    jz      .Lreduce
.Lkt:
    vmovsd  (%rax), %xmm6
    vmulsd  (%r8), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm0, %xmm0
    add     $8, %rax
    add     $8, %r8
    dec     %rcx
    jnz     .Lkt

.Lreduce:
    # horizontal sum of the 4 accumulator lanes
    vextractf128 $1, %ymm0, %xmm6
    vaddpd  %xmm6, %xmm0, %xmm0     # lane0 += lane2, lane1 += lane3
    vunpckhpd %xmm0, %xmm0, %xmm6
    vaddsd  %xmm6, %xmm0, %xmm0     # lane0 = total sum

    vmulsd  (%rsp), %xmm0, %xmm0    # * alpha
    vmovsd  (%r10), %xmm6
    vmulsd  8(%rsp), %xmm6, %xmm6   # beta * C[i][j]
    vaddsd  %xmm6, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10)

    add     $8, %r10                # next C entry
    dec     %r9
    jmp     .Lcol_loop              # r8 now sits at &A[j+1][0]

.Lnext_row:
    inc     %r14                    # i++
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    add     $32, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   syrk, . - syrk
    .section .note.GNU-stack,"",@progbits
