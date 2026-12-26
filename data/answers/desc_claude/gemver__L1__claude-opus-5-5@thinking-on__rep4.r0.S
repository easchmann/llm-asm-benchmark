# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
#
# SysV: rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1,
#       r8=u2, r9=v2, stack: w, x, y, z

    .text
    .globl gemver
    .type gemver, @function
gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # stack args: w=48(%rsp), x=56(%rsp), y=64(%rsp), z=72(%rsp)

    leaq    0(,%rdi,8), %rbx        # row stride in bytes
    movq    %rdi, %r14
    andq    $-4, %r14               # n rounded down to multiple of 4

    vbroadcastsd %xmm0, %ymm0       # alpha
    vbroadcastsd %xmm1, %ymm1       # beta

    # ---------- Step 1: A += u1*v1^T + u2*v2^T ----------
    xorq    %r15, %r15              # i
    movq    %rsi, %rax              # row pointer
.L1i:
    vbroadcastsd (%rdx,%r15,8), %ymm2   # u1[i]
    vbroadcastsd (%r8,%r15,8), %ymm3    # u2[i]
    xorq    %r10, %r10              # j
.L1j:
    cmpq    %r14, %r10
    jae     .L1tail
    vmulpd  (%rcx,%r10,8), %ymm2, %ymm4
    vaddpd  (%rax,%r10,8), %ymm4, %ymm4
    vmulpd  (%r9,%r10,8), %ymm3, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rax,%r10,8)
    addq    $4, %r10
    jmp     .L1j
.L1tail:
    cmpq    %rdi, %r10
    jae     .L1next
    vmulsd  (%rcx,%r10,8), %xmm2, %xmm4
    vaddsd  (%rax,%r10,8), %xmm4, %xmm4
    vmulsd  (%r9,%r10,8), %xmm3, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%rax,%r10,8)
    incq    %r10
    jmp     .L1tail
.L1next:
    addq    %rbx, %rax
    incq    %r15
    cmpq    %rdi, %r15
    jb      .L1i

    # ---------- Step 2: x += beta * A^T y ----------
    movq    56(%rsp), %r11          # x
    movq    64(%rsp), %r12          # y
    xorq    %r15, %r15              # i (column)
.L2i:
    cmpq    %r14, %r15
    jae     .L2tail
    vxorpd  %ymm4, %ymm4, %ymm4
    leaq    (%rsi,%r15,8), %rax
    xorq    %r10, %r10              # j (row)
.L2j:
    vbroadcastsd (%r12,%r10,8), %ymm5
    vmulpd  (%rax), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    addq    %rbx, %rax
    incq    %r10
    cmpq    %rdi, %r10
    jb      .L2j
    vmulpd  %ymm1, %ymm4, %ymm4
    vaddpd  (%r11,%r15,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%r15,8)
    addq    $4, %r15
    jmp     .L2i
.L2tail:
    cmpq    %rdi, %r15
    jae     .L2done
    vxorpd  %xmm4, %xmm4, %xmm4
    leaq    (%rsi,%r15,8), %rax
    xorq    %r10, %r10
.L2tj:
    vmovsd  (%r12,%r10,8), %xmm5
    vmulsd  (%rax), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    addq    %rbx, %rax
    incq    %r10
    cmpq    %rdi, %r10
    jb      .L2tj
    vmulsd  %xmm1, %xmm4, %xmm4
    vaddsd  (%r11,%r15,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%r15,8)
    incq    %r15
    jmp     .L2tail
.L2done:

    # ---------- Step 3: x += z ----------
    movq    72(%rsp), %r13          # z
    xorq    %r10, %r10
.L3v:
    cmpq    %r14, %r10
    jae     .L3tail
    vmovupd (%r11,%r10,8), %ymm4
    vaddpd  (%r13,%r10,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%r10,8)
    addq    $4, %r10
    jmp     .L3v
.L3tail:
    cmpq    %rdi, %r10
    jae     .L3done
    vmovsd  (%r11,%r10,8), %xmm4
    vaddsd  (%r13,%r10,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%r10,8)
    incq    %r10
    jmp     .L3tail
.L3done:

    # ---------- Step 4: w += alpha * A x ----------
    movq    48(%rsp), %r13          # w
    xorq    %r15, %r15              # i
    movq    %rsi, %rax              # row pointer
.L4i:
    vxorpd  %ymm4, %ymm4, %ymm4
    xorq    %r10, %r10
.L4j:
    cmpq    %r14, %r10
    jae     .L4h
    vmovupd (%rax,%r10,8), %ymm5
    vmulpd  (%r11,%r10,8), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    addq    $4, %r10
    jmp     .L4j
.L4h:
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
.L4tail:
    cmpq    %rdi, %r10
    jae     .L4fin
    vmovsd  (%rax,%r10,8), %xmm5
    vmulsd  (%r11,%r10,8), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    incq    %r10
    jmp     .L4tail
.L4fin:
    vmulsd  %xmm0, %xmm4, %xmm4
    vaddsd  (%r13,%r15,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%r15,8)
    addq    %rbx, %rax
    incq    %r15
    cmpq    %rdi, %r15
    jb      .L4i

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
