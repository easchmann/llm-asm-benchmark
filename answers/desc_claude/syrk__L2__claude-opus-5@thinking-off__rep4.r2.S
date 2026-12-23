    .text
    .globl syrk
    .type   syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k]   for j <= i
#
# Stack frame (after callee-saved pushes), addressed off %rsp, size 128:
#    0(%rsp)  : n
#    8(%rsp)  : m
#   16(%rsp)  : A base
#   24(%rsp)  : n*8   (C row stride)
#   32(%rsp)  : m*8   (A row stride)
#   40(%rsp)  : i
#   48(%rsp)  : &A[i][0]
#   56(%rsp)  : &C[i][0]
#   64(%rsp)  : j  (current column index)
#   72(%rsp)  : &A[j][0]
#   80(%rsp)  : columns remaining (i+1-j)
#   88(%rsp)  : alpha (scalar copy)
#   96(%rsp)  : beta  (scalar copy)

syrk:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $128, %rsp

    test    %rdi, %rdi
    jle     .Ldone
    test    %rsi, %rsi
    jle     .Ldone

    vmovsd  %xmm0, 88(%rsp)             # alpha
    vmovsd  %xmm1, 96(%rsp)             # beta

    mov     %rdi, 0(%rsp)               # n
    mov     %rsi, 8(%rsp)               # m
    mov     %rcx, 16(%rsp)              # A
    lea     0(,%rdi,8), %rax
    mov     %rax, 24(%rsp)              # n*8
    lea     0(,%rsi,8), %rax
    mov     %rax, 32(%rsp)              # m*8

    xorl    %eax, %eax
    mov     %rax, 40(%rsp)              # i = 0
    mov     %rcx, 48(%rsp)              # &A[i][0]
    mov     %rdx, 56(%rsp)              # &C[i][0]

# ============================ row loop =============================
.Lrow_loop:
    mov     16(%rsp), %rax
    mov     %rax, 72(%rsp)              # &A[j][0] with j = 0
    xorl    %eax, %eax
    mov     %rax, 64(%rsp)              # j = 0
    mov     40(%rsp), %rax
    inc     %rax
    mov     %rax, 80(%rsp)              # remaining = i+1

# ------------------- 4 columns of C at a time ----------------------
.Lcol4:
    cmpq    $4, 80(%rsp)
    jl      .Lcol1

    mov     48(%rsp), %r14              # Ai = &A[i][0]
    mov     32(%rsp), %r13              # m*8
    mov     8(%rsp), %r12               # m
    mov     72(%rsp), %rax              # &A[j+0][0]
    lea     (%rax,%r13), %rbx           # &A[j+1][0]
    lea     (%rbx,%r13), %rbp           # &A[j+2][0]
    lea     (%rbp,%r13), %r11           # &A[j+3][0]

    vxorpd  %xmm4, %xmm4, %xmm4
    vxorpd  %xmm5, %xmm5, %xmm5
    vxorpd  %xmm6, %xmm6, %xmm6
    vxorpd  %xmm7, %xmm7, %xmm7
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7

    xorl    %r8d, %r8d                  # k = 0
    mov     %r12, %r9
    and     $-4, %r9                    # m & ~3
    test    %r9, %r9
    jle     .Lk1_4

.Lk4_4:
    vmovupd (%r14,%r8,8), %ymm0         # A[i][k..k+3]
    vmovupd (%rax,%r8,8), %ymm1
    vmovupd (%rbx,%r8,8), %ymm2
    vmovupd (%rbp,%r8,8), %ymm3
    vfmadd231pd %ymm0, %ymm1, %ymm4
    vfmadd231pd %ymm0, %ymm2, %ymm5
    vfmadd231pd %ymm0, %ymm3, %ymm6
    vmovupd (%r11,%r8,8), %ymm1
    vfmadd231pd %ymm0, %ymm1, %ymm7
    add     $4, %r8
    cmp     %r9, %r8
    jl      .Lk4_4

.Lk1_4:                                 # scalar tail over k
    cmp     %r12, %r8
    jge     .Lred_4
    vmovsd  (%r14,%r8,8), %xmm0
    vmovsd  (%rax,%r8,8), %xmm1
    vmovsd  (%rbx,%r8,8), %xmm2
    vmovsd  (%rbp,%r8,8), %xmm3
    vfmadd231sd %xmm0, %xmm1, %xmm4
    vfmadd231sd %xmm0, %xmm2, %xmm5
    vfmadd231sd %xmm0, %xmm3, %xmm6
    vmovsd  (%r11,%r8,8), %xmm1
    vfmadd231sd %xmm0, %xmm1, %xmm7
    inc     %r8
    jmp     .Lk1_4

.Lred_4:
    # ymm4 = [a0 a1 a2 a3], ymm5 = [b...], ymm6 = [c...], ymm7 = [d...]
    # want ymm0 = [sum(a) sum(b) sum(c) sum(d)]
    vhaddpd %ymm5, %ymm4, %ymm0         # [a0+a1, b0+b1, a2+a3, b2+b3]
    vhaddpd %ymm7, %ymm6, %ymm1         # [c0+c1, d0+d1, c2+c3, d2+d3]
    vperm2f128 $0x20, %ymm1, %ymm0, %ymm2   # low128(ymm0), low128(ymm1)
                                            #  = [a01, b01, c01, d01]
    vperm2f128 $0x31, %ymm1, %ymm0, %ymm3   # high128(ymm0), high128(ymm1)
                                            #  = [a23, b23, c23, d23]
    vaddpd  %ymm3, %ymm2, %ymm0         # 4 dot products

    # C[i][j..j+3] = beta*C + alpha*dot
    mov     56(%rsp), %r15              # Ci
    mov     64(%rsp), %r10              # j
    vbroadcastsd 96(%rsp), %ymm2        # beta
    vbroadcastsd 88(%rsp), %ymm3        # alpha
    vmovupd (%r15,%r10,8), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vfmadd231pd %ymm3, %ymm0, %ymm1
    vmovupd %ymm1, (%r15,%r10,8)

    add     $4, %r10
    mov     %r10, 64(%rsp)              # j += 4
    subq    $4, 80(%rsp)
    mov     %r13, %rax
    shl     $2, %rax                    # 4 * m*8
    add     %rax, 72(%rsp)              # &A[j][0] += 4 rows
    jmp     .Lcol4

# ------------------- remaining columns, one at a time --------------
.Lcol1:
    cmpq    $0, 80(%rsp)
    jle     .Lrow_next

    mov     48(%rsp), %r14              # Ai
    mov     8(%rsp), %r12               # m
    mov     72(%rsp), %rax              # &A[j][0]

    vxorpd  %xmm4, %xmm4, %xmm4
    vxorpd  %ymm4, %ymm4, %ymm4
    xorl    %r8d, %r8d
    mov     %r12, %r9
    and     $-4, %r9
    test    %r9, %r9
    jle     .Lk1_1

.Lk4_1:
    vmovupd (%r14,%r8,8), %ymm0
    vmovupd (%rax,%r8,8), %ymm1
    vfmadd231pd %ymm0, %ymm1, %ymm4
    add     $4, %r8
    cmp     %r9, %r8
    jl      .Lk4_1

.Lk1_1:
    cmp     %r12, %r8
    jge     .Lred_1
    vmovsd  (%r14,%r8,8), %xmm0
    vmovsd  (%rax,%r8,8), %xmm1
    vfmadd231sd %xmm0, %xmm1, %xmm4
    inc     %r8
    jmp     .Lk1_1

.Lred_1:
    vextractf128 $1, %ymm4, %xmm1
    vaddpd  %xmm4, %xmm1, %xmm1         # [s0+s2, s1+s3]
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm0         # scalar dot product

    mov     56(%rsp), %r15              # Ci
    mov     64(%rsp), %r10              # j
    vmovsd  (%r15,%r10,8), %xmm1
    vmulsd  96(%rsp), %xmm1, %xmm1      # beta * C[i][j]
    vmovsd  88(%rsp), %xmm3             # alpha
    vfmadd231sd %xmm3, %xmm0, %xmm1     # + alpha * dot
    vmovsd  %xmm1, (%r15,%r10,8)

    inc     %r10
    mov     %r10, 64(%rsp)
    subq    $1, 80(%rsp)
    mov     32(%rsp), %rax
    add     %rax, 72(%rsp)              # &A[j][0] += 1 row
    jmp     .Lcol1

# ---------------------------- next row -----------------------------
.Lrow_next:
    mov     40(%rsp), %rax
    inc     %rax
    mov     %rax, 40(%rsp)              # i++
    cmp     0(%rsp), %rax
    jge     .Ldone

    mov     32(%rsp), %rcx
    add     %rcx, 48(%rsp)              # Ai += m*8
    mov     24(%rsp), %rcx
    add     %rcx, 56(%rsp)              # Ci += n*8
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    add     $128, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
