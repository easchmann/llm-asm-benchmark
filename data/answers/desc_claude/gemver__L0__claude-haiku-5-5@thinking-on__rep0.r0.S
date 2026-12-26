    .text
    .globl gemver
    .type gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Register use:
#   r15 = n, rbx = A, rbp = u1, r12 = v1, r13 = u2, r14 = v2
#   Stack (after 6 pushes + sub $16):
#     0(%rsp)  = alpha, 8(%rsp) = beta
#     72(%rsp) = w, 80(%rsp) = x, 88(%rsp) = y, 96(%rsp) = z

gemver:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $16, %rsp

    movsd %xmm0, 0(%rsp)        # alpha
    movsd %xmm1, 8(%rsp)        # beta

    mov %rdi, %r15              # n
    mov %rsi, %rbx              # A
    mov %rdx, %rbp              # u1
    mov %rcx, %r12              # v1
    mov %r8,  %r13              # u2
    mov %r9,  %r14              # v2

    # ------------------------------------------------------------
    # Phase 1: A[i][j] = (A[i][j] + u1[i]*v1[j]) + u2[i]*v2[j]
    # ------------------------------------------------------------
    xor %eax, %eax              # i = 0
.Lp1_i:
    cmp  %r15, %rax
    jge  .Lp1_done
    mov  %rax, %r10
    imul %r15, %r10
    lea  (%rbx,%r10,8), %r11    # r11 = &A[i*n]

    movsd (%rbp,%rax,8), %xmm2  # u1[i]
    unpcklpd %xmm2, %xmm2
    movsd (%r13,%rax,8), %xmm3  # u2[i]
    unpcklpd %xmm3, %xmm3

    xor %edx, %edx              # j = 0
.Lp1_vec:
    lea  2(%rdx), %rcx
    cmp  %r15, %rcx
    jg   .Lp1_tail
    movupd (%r12,%rdx,8), %xmm4 # v1[j..j+1]
    mulpd %xmm2, %xmm4          # u1[i]*v1[j]
    movupd (%r14,%rdx,8), %xmm5 # v2[j..j+1]
    mulpd %xmm3, %xmm5          # u2[i]*v2[j]
    movupd (%r11,%rdx,8), %xmm6 # A[i][j..j+1]
    addpd %xmm4, %xmm6          # A + u1*v1
    addpd %xmm5, %xmm6          # + u2*v2
    movupd %xmm6, (%r11,%rdx,8)
    add  $2, %rdx
    jmp  .Lp1_vec
.Lp1_tail:
    cmp  %r15, %rdx
    jge  .Lp1_next
    movsd (%r12,%rdx,8), %xmm4
    mulsd %xmm2, %xmm4
    movsd (%r14,%rdx,8), %xmm5
    mulsd %xmm3, %xmm5
    movsd (%r11,%rdx,8), %xmm6
    addsd %xmm4, %xmm6
    addsd %xmm5, %xmm6
    movsd %xmm6, (%r11,%rdx,8)
    inc  %rdx
    jmp  .Lp1_tail
.Lp1_next:
    inc  %rax
    jmp  .Lp1_i
.Lp1_done:

    # ------------------------------------------------------------
    # Phase 2: x[i] = x[i] + beta*A[j][i]*y[j]
    # Loop order is j outer, i inner. For each x[i] the terms are
    # still added in increasing j, so the result is identical to
    # the reference, but the access to A is row-wise.
    # ------------------------------------------------------------
    movsd 8(%rsp), %xmm1       # beta
    unpcklpd %xmm1, %xmm1
    mov 80(%rsp), %rdi          # x
    mov 88(%rsp), %rsi          # y

    xor %eax, %eax              # j = 0
.Lp2_j:
    cmp  %r15, %rax
    jge  .Lp2_done
    movsd (%rsi,%rax,8), %xmm3  # y[j]
    unpcklpd %xmm3, %xmm3
    mov  %rax, %r10
    imul %r15, %r10
    lea  (%rbx,%r10,8), %r11    # r11 = &A[j*n]

    xor %edx, %edx              # i = 0
.Lp2_vec:
    lea  2(%rdx), %rcx
    cmp  %r15, %rcx
    jg   .Lp2_tail
    movupd (%r11,%rdx,8), %xmm4 # A[j][i..i+1]
    mulpd %xmm1, %xmm4          # beta*A
    mulpd %xmm3, %xmm4          # *y[j]
    movupd (%rdi,%rdx,8), %xmm5 # x[i..i+1]
    addpd %xmm4, %xmm5
    movupd %xmm5, (%rdi,%rdx,8)
    add  $2, %rdx
    jmp  .Lp2_vec
.Lp2_tail:
    cmp  %r15, %rdx
    jge  .Lp2_next
    movsd (%r11,%rdx,8), %xmm4
    mulsd %xmm1, %xmm4
    mulsd %xmm3, %xmm4
    movsd (%rdi,%rdx,8), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%rdi,%rdx,8)
    inc  %rdx
    jmp  .Lp2_tail
.Lp2_next:
    inc  %rax
    jmp  .Lp2_j
.Lp2_done:

    # ------------------------------------------------------------
    # Phase 3: x[i] = x[i] + z[i]
    # ------------------------------------------------------------
    mov 80(%rsp), %rdi          # x
    mov 96(%rsp), %rsi          # z
    xor %eax, %eax
.Lp3_vec:
    lea  2(%rax), %rcx
    cmp  %r15, %rcx
    jg   .Lp3_tail
    movupd (%rdi,%rax,8), %xmm0
    movupd (%rsi,%rax,8), %xmm1
    addpd %xmm1, %xmm0
    movupd %xmm0, (%rdi,%rax,8)
    add  $2, %rax
    jmp  .Lp3_vec
.Lp3_tail:
    cmp  %r15, %rax
    jge  .Lp3_done
    movsd (%rdi,%rax,8), %xmm0
    addsd (%rsi,%rax,8), %xmm0
    movsd %xmm0, (%rdi,%rax,8)
    inc  %rax
    jmp  .Lp3_tail
.Lp3_done:

    # ------------------------------------------------------------
    # Phase 4: w[i] = w[i] + alpha*A[i][j]*x[j]
    # The j-sum into each w[i] is a sequential reduction; it is kept
    # in the original order so rounding matches the reference.
    # ------------------------------------------------------------
    mov 72(%rsp), %r8           # w
    mov 80(%rsp), %rdi          # x
    movsd 0(%rsp), %xmm2        # alpha

    xor %eax, %eax              # i = 0
.Lp4_i:
    cmp  %r15, %rax
    jge  .Lp4_done
    mov  %rax, %r10
    imul %r15, %r10
    lea  (%rbx,%r10,8), %r11    # r11 = &A[i*n]
    movsd (%r8,%rax,8), %xmm3   # acc = w[i]

    xor %edx, %edx              # j = 0
.Lp4_j:
    cmp  %r15, %rdx
    jge  .Lp4_store
    movsd (%r11,%rdx,8), %xmm4  # A[i][j]
    mulsd %xmm2, %xmm4          # alpha*A[i][j]
    mulsd (%rdi,%rdx,8), %xmm4  # *x[j]
    addsd %xmm4, %xmm3
    inc  %rdx
    jmp  .Lp4_j
.Lp4_store:
    movsd %xmm3, (%r8,%rax,8)
    inc  %rax
    jmp  .Lp4_i
.Lp4_done:

    # ------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------
    add  $16, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .size gemver, .-gemver

    .section .note.GNU-stack,"",@progbits
