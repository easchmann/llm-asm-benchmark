    .text
    .globl gemver
    .type  gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Register use:
#   rdi/xmm0/xmm1 : n, alpha, beta (args; rdi reused as loop index later)
#   rdx=u1, rcx=v1, r8=u2, r9=v2 (kept through phase 1)
#   r10 = A, r15 = n, rbx = w, r12 = x, r13 = y, r14 = z
#   rsp = temp[n] (for sum_j A[j][i]*y[j]), 16-byte aligned
#   rbp = saved frame base (restored in epilogue)

gemver:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Stack args (after return address): w at 8(entry) -> 16(%rbp), etc.
    mov 16(%rbp), %rbx          # w
    mov 24(%rbp), %r12          # x
    mov 32(%rbp), %r13          # y
    mov 40(%rbp), %r14          # z

    mov %rdi, %r15              # n
    mov %rsi, %r10              # A

    # allocate temp[n] on stack, 16-byte aligned
    mov  %r15, %rax
    shl  $3, %rax
    sub  %rax, %rsp
    and  $-16, %rsp

    # ---------------------------------------------------------------
    # Phase 1: A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
    # ---------------------------------------------------------------
    xor  %rdi, %rdi             # i = 0
.L1_i:
    cmp  %r15, %rdi
    jge  .L1_done

    movsd   (%rdx,%rdi,8), %xmm2    # u1[i]
    unpcklpd %xmm2, %xmm2           # [u1[i], u1[i]]
    movsd   (%r8,%rdi,8), %xmm3     # u2[i]
    unpcklpd %xmm3, %xmm3           # [u2[i], u2[i]]

    mov  %r15, %rax
    imul %rdi, %rax
    lea  (%r10,%rax,8), %r11        # &A[i][0]

    xor  %rsi, %rsi                 # j = 0
.L1_jv:
    lea  2(%rsi), %rax
    cmp  %r15, %rax
    jg   .L1_js
    movupd (%rcx,%rsi,8), %xmm4     # v1[j..j+1]
    mulpd  %xmm2, %xmm4             # u1[i]*v1[j..]
    movupd (%r11,%rsi,8), %xmm5     # A[i][j..]
    addpd  %xmm4, %xmm5             # A + u1*v1
    movupd (%r9,%rsi,8), %xmm6      # v2[j..]
    mulpd  %xmm3, %xmm6             # u2[i]*v2[j..]
    addpd  %xmm6, %xmm5             # + u2*v2
    movupd %xmm5, (%r11,%rsi,8)
    add  $2, %rsi
    jmp  .L1_jv
.L1_js:
    cmp  %r15, %rsi
    jge  .L1_je
    movsd (%rcx,%rsi,8), %xmm4
    mulsd %xmm2, %xmm4
    movsd (%r11,%rsi,8), %xmm5
    addsd %xmm4, %xmm5
    movsd (%r9,%rsi,8), %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, (%r11,%rsi,8)
    inc  %rsi
    jmp  .L1_js
.L1_je:
    inc  %rdi
    jmp  .L1_i
.L1_done:

    # ---------------------------------------------------------------
    # Phase 2a: temp[i] = 0
    # ---------------------------------------------------------------
    xor  %rdi, %rdi
.L2z:
    cmp  %r15, %rdi
    jge  .L2z_done
    xorpd %xmm2, %xmm2
    movsd %xmm2, (%rsp,%rdi,8)
    inc  %rdi
    jmp  .L2z
.L2z_done:

    # ---------------------------------------------------------------
    # Phase 2b: temp[i] += A[j][i] * y[j]   (row-wise over j)
    # ---------------------------------------------------------------
    xor  %rdi, %rdi                 # j = 0
.L2_j:
    cmp  %r15, %rdi
    jge  .L2_done

    movsd   (%r13,%rdi,8), %xmm2    # y[j]
    unpcklpd %xmm2, %xmm2

    mov  %r15, %rax
    imul %rdi, %rax
    lea  (%r10,%rax,8), %r11        # &A[j][0]

    xor  %rsi, %rsi                 # i = 0
.L2_iv:
    lea  2(%rsi), %rax
    cmp  %r15, %rax
    jg   .L2_is
    movupd (%r11,%rsi,8), %xmm4     # A[j][i..]
    mulpd  %xmm2, %xmm4             # * y[j]
    movupd (%rsp,%rsi,8), %xmm5     # temp[i..]
    addpd  %xmm4, %xmm5
    movupd %xmm5, (%rsp,%rsi,8)
    add  $2, %rsi
    jmp  .L2_iv
.L2_is:
    cmp  %r15, %rsi
    jge  .L2_ie
    movsd (%r11,%rsi,8), %xmm4
    mulsd %xmm2, %xmm4
    movsd (%rsp,%rsi,8), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%rsp,%rsi,8)
    inc  %rsi
    jmp  .L2_is
.L2_ie:
    inc  %rdi
    jmp  .L2_j
.L2_done:

    # ---------------------------------------------------------------
    # Phase 2c: x[i] += beta * temp[i]
    # ---------------------------------------------------------------
    xor  %rdi, %rdi
.L2c:
    cmp  %r15, %rdi
    jge  .L2c_done
    movsd (%rsp,%rdi,8), %xmm2
    mulsd %xmm1, %xmm2              # beta * temp[i]
    movsd (%r12,%rdi,8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r12,%rdi,8)
    inc  %rdi
    jmp  .L2c
.L2c_done:

    # ---------------------------------------------------------------
    # Phase 3: x[i] += z[i]
    # ---------------------------------------------------------------
    xor  %rdi, %rdi
.L3:
    cmp  %r15, %rdi
    jge  .L3_done
    movsd (%r12,%rdi,8), %xmm2
    addsd (%r14,%rdi,8), %xmm2
    movsd %xmm2, (%r12,%rdi,8)
    inc  %rdi
    jmp  .L3
.L3_done:

    # ---------------------------------------------------------------
    # Phase 4: w[i] += alpha * sum_j A[i][j] * x[j]
    # ---------------------------------------------------------------
    xor  %rdi, %rdi                 # i = 0
.L4_i:
    cmp  %r15, %rdi
    jge  .L4_done

    mov  %r15, %rax
    imul %rdi, %rax
    lea  (%r10,%rax,8), %r11        # &A[i][0]

    xorpd %xmm4, %xmm4              # packed accumulator
    xor  %rsi, %rsi                 # j = 0
.L4_jv:
    lea  2(%rsi), %rax
    cmp  %r15, %rax
    jg   .L4_js
    movupd (%r11,%rsi,8), %xmm5     # A[i][j..]
    movupd (%r12,%rsi,8), %xmm6     # x[j..]
    mulpd  %xmm6, %xmm5
    addpd  %xmm5, %xmm4
    add  $2, %rsi
    jmp  .L4_jv
.L4_js:
    cmp  %r15, %rsi
    jge  .L4_je
    movsd (%r11,%rsi,8), %xmm5
    mulsd (%r12,%rsi,8), %xmm5
    addsd %xmm5, %xmm4
    inc  %rsi
    jmp  .L4_js
.L4_je:
    # horizontal sum of xmm4 into xmm4.lo
    movapd %xmm4, %xmm5
    unpckhpd %xmm5, %xmm5
    addsd  %xmm5, %xmm4

    mulsd %xmm0, %xmm4              # alpha * sum
    movsd (%rbx,%rdi,8), %xmm3
    addsd %xmm4, %xmm3
    movsd %xmm3, (%rbx,%rdi,8)
    inc  %rdi
    jmp  .L4_i
.L4_done:

    # ---------------------------------------------------------------
    # Epilogue
    # ---------------------------------------------------------------
    lea  -40(%rbp), %rsp            # restore to after pushes of r15
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret

    .size gemver, .-gemver

    .section .note.GNU-stack,"",@progbits
