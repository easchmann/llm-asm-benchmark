    .text
    .globl gemver
    .type gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Integer args: rdi=n, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
# Stack args (relative to rbp after push %rbp): 16(%rbp)=w,24(%rbp)=x,32(%rbp)=y,40(%rbp)=z
# FP args: xmm0=alpha, xmm1=beta

gemver:
    push %rbp
    mov  %rsp, %rbp
    sub  $96, %rsp

    mov  %rdi, -8(%rbp)      # n
    movsd %xmm0, -16(%rbp)   # alpha
    movsd %xmm1, -24(%rbp)   # beta
    mov  %rsi, -32(%rbp)     # A
    mov  %rdx, -40(%rbp)     # u1
    mov  %rcx, -48(%rbp)     # v1
    mov  %r8,  -56(%rbp)     # u2
    mov  %r9,  -64(%rbp)     # v2

    mov  16(%rbp), %rax
    mov  %rax, -72(%rbp)     # w
    mov  24(%rbp), %rax
    mov  %rax, -80(%rbp)     # x
    mov  32(%rbp), %rax
    mov  %rax, -88(%rbp)     # y
    mov  40(%rbp), %rax
    mov  %rax, -96(%rbp)     # z

    # ---------------------------------------------------------
    # Loop 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ---------------------------------------------------------
    mov  -8(%rbp), %r10      # n
    xor  %r11, %r11          # i = 0
.L1_i:
    cmp  %r10, %r11
    jge  .L1_end

    mov  -40(%rbp), %rax
    movsd (%rax,%r11,8), %xmm2   # u1[i]
    mov  -56(%rbp), %rax
    movsd (%rax,%r11,8), %xmm3   # u2[i]

    mov  %r11, %r9
    imul %r10, %r9                # r9 = i*n

    mov  -32(%rbp), %rdx           # A base
    mov  -48(%rbp), %rsi            # v1 base
    mov  -64(%rbp), %rdi             # v2 base

    xor  %rax, %rax                  # j = 0
.L1_j:
    cmp  %r10, %rax
    jge  .L1_j_end

    movsd (%rsi,%rax,8), %xmm4     # v1[j]
    mulsd %xmm2, %xmm4             # u1[i]*v1[j]
    movsd (%rdi,%rax,8), %xmm5     # v2[j]
    mulsd %xmm3, %xmm5             # u2[i]*v2[j]
    addsd %xmm5, %xmm4

    mov  %r9, %r8
    add  %rax, %r8                 # r8 = i*n+j
    movsd (%rdx,%r8,8), %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, (%rdx,%r8,8)

    inc  %rax
    jmp  .L1_j
.L1_j_end:
    inc  %r11
    jmp  .L1_i
.L1_end:

    # ---------------------------------------------------------
    # Loop 2: x[i] += beta * A[j*n+i] * y[j]
    # ---------------------------------------------------------
    mov  -8(%rbp), %r10
    movsd -24(%rbp), %xmm7   # beta (kept resident)
    xor  %r11, %r11          # i = 0
.L2_i:
    cmp  %r10, %r11
    jge  .L2_end

    mov  -80(%rbp), %rax
    movsd (%rax,%r11,8), %xmm2   # x[i]

    mov  -32(%rbp), %rdx          # A base
    mov  -88(%rbp), %rsi           # y base
    xor  %rcx, %rcx                # j = 0
.L2_j:
    cmp  %r10, %rcx
    jge  .L2_j_end

    mov  %rcx, %r8
    imul %r10, %r8               # r8 = j*n
    add  %r11, %r8               # r8 = j*n+i

    movsd (%rdx,%r8,8), %xmm3    # A[j*n+i]
    mulsd %xmm7, %xmm3           # beta * A[...]
    movsd (%rsi,%rcx,8), %xmm4   # y[j]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2

    inc  %rcx
    jmp  .L2_j
.L2_j_end:
    mov  -80(%rbp), %rax
    movsd %xmm2, (%rax,%r11,8)
    inc  %r11
    jmp  .L2_i
.L2_end:

    # ---------------------------------------------------------
    # Loop 3: x[i] += z[i]
    # ---------------------------------------------------------
    mov  -8(%rbp), %r10
    xor  %r11, %r11
.L3_i:
    cmp  %r10, %r11
    jge  .L3_end

    mov  -80(%rbp), %rax
    movsd (%rax,%r11,8), %xmm2
    mov  -96(%rbp), %rdx
    movsd (%rdx,%r11,8), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%rax,%r11,8)

    inc  %r11
    jmp  .L3_i
.L3_end:

    # ---------------------------------------------------------
    # Loop 4: w[i] += alpha * A[i*n+j] * x[j]
    # ---------------------------------------------------------
    mov  -8(%rbp), %r10
    movsd -16(%rbp), %xmm7   # alpha (kept resident)
    xor  %r11, %r11
.L4_i:
    cmp  %r10, %r11
    jge  .L4_end

    mov  -72(%rbp), %rax
    movsd (%rax,%r11,8), %xmm2   # w[i]

    mov  %r11, %r9
    imul %r10, %r9                # r9 = i*n

    mov  -32(%rbp), %rdx           # A base
    mov  -80(%rbp), %rsi            # x base
    xor  %rcx, %rcx                  # j = 0
.L4_j:
    cmp  %r10, %rcx
    jge  .L4_j_end

    mov  %r9, %r8
    add  %rcx, %r8                 # r8 = i*n+j
    movsd (%rdx,%r8,8), %xmm3      # A[i*n+j]
    mulsd %xmm7, %xmm3             # alpha * A[...]
    movsd (%rsi,%rcx,8), %xmm4     # x[j]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2

    inc  %rcx
    jmp  .L4_j
.L4_j_end:
    mov  -72(%rbp), %rax
    movsd %xmm2, (%rax,%r11,8)
    inc  %r11
    jmp  .L4_i
.L4_end:

    mov  %rbp, %rsp
    pop  %rbp
    ret

    .size gemver, .-gemver
