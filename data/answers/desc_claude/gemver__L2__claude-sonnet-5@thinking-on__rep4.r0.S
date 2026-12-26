# gemver: A = A + u1*v1^T + u2*v2^T ; x = x + beta*A^T*y + z ; w = w + alpha*A*x
#
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
#
# SysV AMD64 ABI:
#   rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = u1, rcx = v1,
#   r8 = u2, r9 = v2, stack: w, x, y, z

.globl gemver
.text
gemver:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # move incoming integer args into persistent registers
    movq %rdi, %r12        # n
    movq %rsi, %r13        # A
    movq %rdx, %r14        # u1
    movq %rcx, %r15        # v1
    movq %r8,  %rbx        # u2
    movq %r9,  %rbp        # v2

    # stack args (after 6 pushes, +48 bytes offset from entry layout)
    movq 56(%rsp), %rdi     # w
    movq 64(%rsp), %rsi     # x
    movq 72(%rsp), %rdx     # y
    movq 80(%rsp), %rcx     # z

    vbroadcastsd %xmm0, %ymm14   # alpha broadcast (xmm14 = scalar alpha)
    vbroadcastsd %xmm1, %ymm15   # beta broadcast  (xmm15 = scalar beta)

    movq %r12, %r10
    andq $-4, %r10               # n4 = n rounded down to multiple of 4

    # ================= Step 1: A = A + u1*v1^T + u2*v2^T =================
    xorq %r8, %r8             # i = 0
    movq %r13, %r9            # rowptr = A
.Lstep1_outer:
    cmpq %r12, %r8
    jge .Lstep1_done
    vmovsd (%r14,%r8,8), %xmm0   # u1[i]
    vmovsd (%rbx,%r8,8), %xmm1   # u2[i]
    vbroadcastsd %xmm0, %ymm4
    vbroadcastsd %xmm1, %ymm5
    xorq %rax, %rax
.Lstep1_vec:
    cmpq %r10, %rax
    jge .Lstep1_rem
    vmovupd (%r15,%rax,8), %ymm0
    vmovupd (%rbp,%rax,8), %ymm1
    vmulpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm5, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd (%r9,%rax,8), %ymm2
    vaddpd %ymm2, %ymm0, %ymm2
    vmovupd %ymm2, (%r9,%rax,8)
    addq $4, %rax
    jmp .Lstep1_vec
.Lstep1_rem:
    cmpq %r12, %rax
    jge .Lstep1_row_done
    vmovsd (%r15,%rax,8), %xmm0
    vmovsd (%rbp,%rax,8), %xmm1
    vmulsd %xmm4, %xmm0, %xmm0
    vmulsd %xmm5, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd (%r9,%rax,8), %xmm2
    vaddsd %xmm2, %xmm0, %xmm2
    vmovsd %xmm2, (%r9,%rax,8)
    incq %rax
    jmp .Lstep1_rem
.Lstep1_row_done:
    leaq (%r9,%r12,8), %r9
    incq %r8
    jmp .Lstep1_outer
.Lstep1_done:

    # ================= allocate temp[0..n-1] on stack =================
    movq %r12, %rax
    shlq $3, %rax
    addq $15, %rax
    andq $-16, %rax
    subq %rax, %rsp
    movq %rsp, %r11            # temp buffer pointer

    # ---- Step 2a: zero temp ----
    xorq %rax, %rax
.Lstep2z_vec:
    cmpq %r10, %rax
    jge .Lstep2z_rem
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rax,8)
    addq $4, %rax
    jmp .Lstep2z_vec
.Lstep2z_rem:
    cmpq %r12, %rax
    jge .Lstep2z_done
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r11,%rax,8)
    incq %rax
    jmp .Lstep2z_rem
.Lstep2z_done:

    # ---- Step 2b: temp[j] += A[i][j]*y[i]  (row-major accumulation) ----
    xorq %r8, %r8
    movq %r13, %r9
.Lstep2_outer:
    cmpq %r12, %r8
    jge .Lstep2_outer_done
    vmovsd (%rdx,%r8,8), %xmm0   # y[i]
    vbroadcastsd %xmm0, %ymm4
    xorq %rax, %rax
.Lstep2_inner_vec:
    cmpq %r10, %rax
    jge .Lstep2_inner_rem
    vmovupd (%r9,%rax,8), %ymm0
    vmulpd %ymm4, %ymm0, %ymm0
    vmovupd (%r11,%rax,8), %ymm1
    vaddpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r11,%rax,8)
    addq $4, %rax
    jmp .Lstep2_inner_vec
.Lstep2_inner_rem:
    cmpq %r12, %rax
    jge .Lstep2_inner_done
    vmovsd (%r9,%rax,8), %xmm0
    vmulsd %xmm4, %xmm0, %xmm0
    vmovsd (%r11,%rax,8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r11,%rax,8)
    incq %rax
    jmp .Lstep2_inner_rem
.Lstep2_inner_done:
    leaq (%r9,%r12,8), %r9
    incq %r8
    jmp .Lstep2_outer
.Lstep2_outer_done:

    # ---- Step 2c: x = x + beta*temp + z ----
    xorq %rax, %rax
.Lstep2f_vec:
    cmpq %r10, %rax
    jge .Lstep2f_rem
    vmovupd (%r11,%rax,8), %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd (%rsi,%rax,8), %ymm1
    vaddpd %ymm0, %ymm1, %ymm1
    vmovupd (%rcx,%rax,8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rax,8)
    addq $4, %rax
    jmp .Lstep2f_vec
.Lstep2f_rem:
    cmpq %r12, %rax
    jge .Lstep2f_done
    vmovsd (%r11,%rax,8), %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd (%rsi,%rax,8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd (%rcx,%rax,8), %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi,%rax,8)
    incq %rax
    jmp .Lstep2f_rem
.Lstep2f_done:

    # ---- free temp buffer ----
    movq %r12, %rax
    shlq $3, %rax
    addq $15, %rax
    andq $-16, %rax
    addq %rax, %rsp

    # ================= Step 3: w = w + alpha*A*x =================
    xorq %r8, %r8
    movq %r13, %r9
.Lstep3_outer:
    cmpq %r12, %r8
    jge .Lstep3_done
    vxorpd %ymm6, %ymm6, %ymm6
    xorq %rax, %rax
.Lstep3_inner_vec:
    cmpq %r10, %rax
    jge .Lstep3_inner_rem
    vmovupd (%r9,%rax,8), %ymm0
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm0, %ymm6, %ymm6
    addq $4, %rax
    jmp .Lstep3_inner_vec
.Lstep3_inner_rem:
    vextractf128 $1, %ymm6, %xmm7
    vaddpd %xmm7, %xmm6, %xmm6
    vhaddpd %xmm6, %xmm6, %xmm6
.Lstep3_rem_loop:
    cmpq %r12, %rax
    jge .Lstep3_inner_done
    vmovsd (%r9,%rax,8), %xmm0
    vmovsd (%rsi,%rax,8), %xmm1
    vmulsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm0, %xmm6, %xmm6
    incq %rax
    jmp .Lstep3_rem_loop
.Lstep3_inner_done:
    vmulsd %xmm14, %xmm6, %xmm6
    vmovsd (%rdi,%r8,8), %xmm0
    vaddsd %xmm6, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi,%r8,8)
    leaq (%r9,%r12,8), %r9
    incq %r8
    jmp .Lstep3_outer
.Lstep3_done:

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
