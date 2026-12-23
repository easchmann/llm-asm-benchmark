# gemver: x86-64 SysV AT&T syntax implementation
#
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Incoming registers:
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A
#   rdx = u1
#   rcx = v1
#   r8  = u2
#   r9  = v2
#   stack: w, x, y, z

    .text
    .globl gemver
    .type gemver,@function
gemver:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $80, %rsp

    # Save all pointer/size arguments into a local stack frame so we
    # have plenty of free general purpose registers for the loops.
    mov  %rdi, 0(%rsp)      # n
    mov  %rsi, 8(%rsp)      # A
    mov  %rdx, 16(%rsp)     # u1
    mov  %rcx, 24(%rsp)     # v1
    mov  %r8,  32(%rsp)     # u2
    mov  %r9,  40(%rsp)     # v2

    mov  136(%rsp), %rax
    mov  %rax, 48(%rsp)     # w
    mov  144(%rsp), %rax
    mov  %rax, 56(%rsp)     # x
    mov  152(%rsp), %rax
    mov  %rax, 64(%rsp)     # y
    mov  160(%rsp), %rax
    mov  %rax, 72(%rsp)     # z

    mov  0(%rsp), %r12      # n  (kept live for whole function)
    mov  8(%rsp), %r13      # A  (kept live for whole function)

    # ---------------------------------------------------------------
    # Loop 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ---------------------------------------------------------------
    mov  16(%rsp), %r14     # u1
    mov  24(%rsp), %r15     # v1
    mov  32(%rsp), %rbx     # u2
    mov  40(%rsp), %rbp     # v2

    xor  %rcx, %rcx
.L1_i:
    cmp  %r12, %rcx
    jge  .L1_i_end

    vbroadcastsd (%r14,%rcx,8), %ymm2   # u1[i]
    vbroadcastsd (%rbx,%rcx,8), %ymm3   # u2[i]

    mov  %rcx, %rax
    imul %r12, %rax
    lea  (%r13,%rax,8), %r9             # row = A + i*n

    xor  %rdx, %rdx
.L1_j_vec:
    mov  %r12, %rax
    sub  %rdx, %rax
    cmp  $4, %rax
    jl   .L1_j_tail

    vmovupd (%r15,%rdx,8), %ymm4        # v1[j..j+3]
    vmovupd (%rbp,%rdx,8), %ymm5        # v2[j..j+3]
    vmovupd (%r9,%rdx,8),  %ymm6        # A[row+j..j+3]
    vmulpd  %ymm2, %ymm4, %ymm4
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r9,%rdx,8)

    add  $4, %rdx
    jmp  .L1_j_vec

.L1_j_tail:
    cmp  %r12, %rdx
    jge  .L1_j_end

    vmovsd (%r15,%rdx,8), %xmm4
    vmovsd (%rbp,%rdx,8), %xmm5
    vmovsd (%r9,%rdx,8),  %xmm6
    vmulsd %xmm2, %xmm4, %xmm4
    vmulsd %xmm3, %xmm5, %xmm5
    vaddsd %xmm4, %xmm6, %xmm6
    vaddsd %xmm5, %xmm6, %xmm6
    vmovsd %xmm6, (%r9,%rdx,8)

    inc  %rdx
    jmp  .L1_j_tail

.L1_j_end:
    inc  %rcx
    jmp  .L1_i
.L1_i_end:

    # ---------------------------------------------------------------
    # Loop 2: x[i] += beta * A[j*n+i] * y[j]
    # (kept scalar, sequential in j, to preserve summation order)
    # ---------------------------------------------------------------
    mov  56(%rsp), %r14     # x
    mov  64(%rsp), %r15     # y
    lea  0(,%r12,8), %r8    # stride = n*8

    xor  %rcx, %rcx
.L2_i:
    cmp  %r12, %rcx
    jge  .L2_i_end

    vmovsd (%r14,%rcx,8), %xmm4         # x[i]
    lea  (%r13,%rcx,8), %rax            # &A[0*n + i]

    xor  %rdx, %rdx
.L2_j:
    cmp  %r12, %rdx
    jge  .L2_j_end

    vmovsd (%rax), %xmm5
    vmovsd (%r15,%rdx,8), %xmm6
    vmulsd %xmm1, %xmm5, %xmm5          # beta * A[j*n+i]
    vmulsd %xmm6, %xmm5, %xmm5          # * y[j]
    vaddsd %xmm5, %xmm4, %xmm4

    add  %r8, %rax
    inc  %rdx
    jmp  .L2_j
.L2_j_end:
    vmovsd %xmm4, (%r14,%rcx,8)
    inc  %rcx
    jmp  .L2_i
.L2_i_end:

    # ---------------------------------------------------------------
    # Loop 3: x[i] += z[i]
    # ---------------------------------------------------------------
    mov  72(%rsp), %rbx     # z

    xor  %rcx, %rcx
.L3_vec:
    mov  %r12, %rax
    sub  %rcx, %rax
    cmp  $4, %rax
    jl   .L3_tail

    vmovupd (%r14,%rcx,8), %ymm4
    vmovupd (%rbx,%rcx,8), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rcx,8)

    add  $4, %rcx
    jmp  .L3_vec
.L3_tail:
    cmp  %r12, %rcx
    jge  .L3_end

    vmovsd (%r14,%rcx,8), %xmm4
    vmovsd (%rbx,%rcx,8), %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r14,%rcx,8)

    inc  %rcx
    jmp  .L3_tail
.L3_end:

    # ---------------------------------------------------------------
    # Loop 4: w[i] += alpha * A[i*n+j] * x[j]
    # (kept scalar, sequential in j, to preserve summation order)
    # ---------------------------------------------------------------
    mov  48(%rsp), %r15     # w

    xor  %rcx, %rcx
.L4_i:
    cmp  %r12, %rcx
    jge  .L4_i_end

    vmovsd (%r15,%rcx,8), %xmm4         # w[i]

    mov  %rcx, %rax
    imul %r12, %rax
    lea  (%r13,%rax,8), %r9             # row = A + i*n

    xor  %rdx, %rdx
.L4_j:
    cmp  %r12, %rdx
    jge  .L4_j_end

    vmovsd (%r9,%rdx,8), %xmm5
    vmovsd (%r14,%rdx,8), %xmm6
    vmulsd %xmm0, %xmm5, %xmm5          # alpha * A[i*n+j]
    vmulsd %xmm6, %xmm5, %xmm5          # * x[j]
    vaddsd %xmm5, %xmm4, %xmm4

    inc  %rdx
    jmp  .L4_j
.L4_j_end:
    vmovsd %xmm4, (%r15,%rcx,8)
    inc  %rcx
    jmp  .L4_i
.L4_i_end:

    add  $80, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .size gemver, .-gemver
