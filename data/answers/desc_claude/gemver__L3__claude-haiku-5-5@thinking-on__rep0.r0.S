# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# SysV AMD64 ABI:
#   rdi = n, xmm0 = alpha, xmm1 = beta
#   rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
#   stack: w, x, y, z (8 bytes each, after return address)

    .text
    .globl gemver
    .type  gemver, @function

gemver:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Stack arguments after 6 pushes (48 bytes) + return address (8 bytes)
    mov     56(%rsp), %r10          # w
    mov     64(%rsp), %r11          # x
    mov     72(%rsp), %rax          # y
    mov     80(%rsp), %rbx          # z

    mov     %rdi, %r15
    and     $-2, %r15               # r15 = n & ~1 (vector limit)

    # ------------------------------------------------------------
    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ------------------------------------------------------------
    xor     %r12, %r12              # i = 0
.Lrow1:
    cmp     %rdi, %r12
    jge     .Lstep2

    mov     %r12, %r14
    imul    %rdi, %r14
    lea     (%rsi,%r14,8), %r14     # r14 = &A[i][0]

    movsd   (%rdx,%r12,8), %xmm2    # u1[i]
    unpcklpd %xmm2, %xmm2
    movsd   (%r8,%r12,8), %xmm3     # u2[i]
    unpcklpd %xmm3, %xmm3

    xor     %r13, %r13              # j = 0
.Lvec1:
    cmp     %r15, %r13
    jge     .Ltail1
    movupd  (%rcx,%r13,8), %xmm4    # v1[j..j+1]
    mulpd   %xmm2, %xmm4            # u1[i]*v1[j]
    movupd  (%r9,%r13,8), %xmm5     # v2[j..j+1]
    mulpd   %xmm3, %xmm5            # u2[i]*v2[j]
    movupd  (%r14,%r13,8), %xmm6    # A[i][j..j+1]
    addpd   %xmm4, %xmm6
    addpd   %xmm5, %xmm6
    movupd  %xmm6, (%r14,%r13,8)
    add     $2, %r13
    jmp     .Lvec1

.Ltail1:
    cmp     %rdi, %r13
    jge     .Lrow1next
    movsd   (%rcx,%r13,8), %xmm4
    mulsd   %xmm2, %xmm4
    movsd   (%r9,%r13,8), %xmm5
    mulsd   %xmm3, %xmm5
    movsd   (%r14,%r13,8), %xmm6
    addsd   %xmm4, %xmm6
    addsd   %xmm5, %xmm6
    movsd   %xmm6, (%r14,%r13,8)
    inc     %r13
    jmp     .Ltail1

.Lrow1next:
    inc     %r12
    jmp     .Lrow1

    # ------------------------------------------------------------
    # Step 2: x[i] += beta * sum_j A[j][i]*y[j]  (then x[i] += z[i])
    # Loop over rows j, accumulating into x (vectorized over i).
    # ------------------------------------------------------------
.Lstep2:
    xor     %r12, %r12              # j = 0
.Lj2:
    cmp     %rdi, %r12
    jge     .Lstep2z

    movsd   (%rax,%r12,8), %xmm2    # y[j]
    mulsd   %xmm1, %xmm2            # beta*y[j]
    unpcklpd %xmm2, %xmm2

    mov     %r12, %r14
    imul    %rdi, %r14
    lea     (%rsi,%r14,8), %r14     # r14 = &A[j][0]

    xor     %r13, %r13              # i = 0
.Li2v:
    cmp     %r15, %r13
    jge     .Li2t
    movupd  (%r14,%r13,8), %xmm4    # A[j][i..i+1]
    mulpd   %xmm2, %xmm4
    movupd  (%r11,%r13,8), %xmm5    # x[i..i+1]
    addpd   %xmm4, %xmm5
    movupd  %xmm5, (%r11,%r13,8)
    add     $2, %r13
    jmp     .Li2v

.Li2t:
    cmp     %rdi, %r13
    jge     .Lj2next
    movsd   (%r14,%r13,8), %xmm4
    mulsd   %xmm2, %xmm4
    movsd   (%r11,%r13,8), %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, (%r11,%r13,8)
    inc     %r13
    jmp     .Li2t

.Lj2next:
    inc     %r12
    jmp     .Lj2

.Lstep2z:
    xor     %r13, %r13              # i = 0
.Lz:
    cmp     %rdi, %r13
    jge     .Lstep3
    movsd   (%r11,%r13,8), %xmm4
    addsd   (%rbx,%r13,8), %xmm4    # + z[i]
    movsd   %xmm4, (%r11,%r13,8)
    inc     %r13
    jmp     .Lz

    # ------------------------------------------------------------
    # Step 3: w[i] += alpha * sum_j A[i][j]*x[j]   (x is updated)
    # ------------------------------------------------------------
.Lstep3:
    xor     %r12, %r12              # i = 0
.Li3:
    cmp     %rdi, %r12
    jge     .Ldone

    mov     %r12, %r14
    imul    %rdi, %r14
    lea     (%rsi,%r14,8), %r14     # r14 = &A[i][0]

    xorpd   %xmm2, %xmm2            # vector accumulator
    xor     %r13, %r13              # j = 0
.Lj3v:
    cmp     %r15, %r13
    jge     .Lj3hsum
    movupd  (%r14,%r13,8), %xmm4    # A[i][j..j+1]
    movupd  (%r11,%r13,8), %xmm5    # x[j..j+1]
    mulpd   %xmm5, %xmm4
    addpd   %xmm4, %xmm2
    add     $2, %r13
    jmp     .Lj3v

.Lj3hsum:
    movapd  %xmm2, %xmm3
    unpckhpd %xmm3, %xmm3
    addsd   %xmm3, %xmm2            # low lane = horizontal sum

.Lj3t:
    cmp     %rdi, %r13
    jge     .Lj3fin
    movsd   (%r14,%r13,8), %xmm4
    mulsd   (%r11,%r13,8), %xmm4
    addsd   %xmm4, %xmm2
    inc     %r13
    jmp     .Lj3t

.Lj3fin:
    mulsd   %xmm0, %xmm2            # alpha * sum
    addsd   (%r10,%r12,8), %xmm2    # + w[i]
    movsd   %xmm2, (%r10,%r12,8)
    inc     %r12
    jmp     .Li3

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   gemver, .-gemver

    .section .note.GNU-stack,"",@progbits
