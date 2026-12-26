    .text
    .globl  mm2
    .type   mm2, @function
# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
# rdi=ni rsi=nj rdx=nk rcx=nl xmm0=alpha xmm1=beta r8=tmp r9=A
# stack: B, C, D
mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # after 6 pushes: B=56(%rsp), C=64(%rsp), D=72(%rsp)

    # ---------------- Phase 1: tmp = alpha*A*B ----------------
    movq    56(%rsp), %r10          # B
    movq    %rsi, %r11
    andq    $-4, %r11               # nj & ~3
    xorq    %r12, %r12              # i
    movq    %r8, %r13               # tmp row
    movq    %r9, %r14               # A row
.L1i:
    vxorpd  %ymm2, %ymm2, %ymm2
    xorl    %eax, %eax
.L1z:
    cmpq    %r11, %rax
    jge     .L1zt
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L1z
.L1zt:
    cmpq    %rsi, %rax
    jge     .L1zd
    vmovsd  %xmm2, (%r13,%rax,8)
    incq    %rax
    jmp     .L1zt
.L1zd:
    xorq    %r15, %r15              # k
    movq    %r10, %rbp              # B row k
.L1k:
    cmpq    %rdx, %r15
    jge     .L1kd
    vmulsd  (%r14,%r15,8), %xmm0, %xmm3     # alpha*A[i][k]
    vbroadcastsd %xmm3, %ymm3
    xorl    %eax, %eax
.L1j:
    cmpq    %r11, %rax
    jge     .L1jt
    vmulpd  (%rbp,%rax,8), %ymm3, %ymm4
    vaddpd  (%r13,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L1j
.L1jt:
    cmpq    %rsi, %rax
    jge     .L1jd
    vmulsd  (%rbp,%rax,8), %xmm3, %xmm4
    vaddsd  (%r13,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%rax,8)
    incq    %rax
    jmp     .L1jt
.L1jd:
    leaq    (%rbp,%rsi,8), %rbp
    incq    %r15
    jmp     .L1k
.L1kd:
    leaq    (%r13,%rsi,8), %r13
    leaq    (%r14,%rdx,8), %r14
    incq    %r12
    cmpq    %rdi, %r12
    jl      .L1i

    # ---------------- Phase 2: D = beta*D + tmp*C ----------------
    movq    64(%rsp), %r10          # C
    movq    72(%rsp), %rbx          # D
    movq    %rcx, %r11
    andq    $-4, %r11               # nl & ~3
    vbroadcastsd %xmm1, %ymm1
    xorq    %r12, %r12              # i
    movq    %r8, %r13               # tmp row
    movq    %rbx, %r14              # D row
.L2i:
    xorl    %eax, %eax
.L2s:
    cmpq    %r11, %rax
    jge     .L2st
    vmulpd  (%r14,%rax,8), %ymm1, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .L2s
.L2st:
    cmpq    %rcx, %rax
    jge     .L2sd
    vmulsd  (%r14,%rax,8), %xmm1, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    incq    %rax
    jmp     .L2st
.L2sd:
    xorq    %r15, %r15              # k
    movq    %r10, %rbp              # C row k
.L2k:
    cmpq    %rsi, %r15
    jge     .L2kd
    vbroadcastsd (%r13,%r15,8), %ymm3
    xorl    %eax, %eax
.L2j:
    cmpq    %r11, %rax
    jge     .L2jt
    vmulpd  (%rbp,%rax,8), %ymm3, %ymm4
    vaddpd  (%r14,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .L2j
.L2jt:
    cmpq    %rcx, %rax
    jge     .L2jd
    vmulsd  (%rbp,%rax,8), %xmm3, %xmm4
    vaddsd  (%r14,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    incq    %rax
    jmp     .L2jt
.L2jd:
    leaq    (%rbp,%rcx,8), %rbp
    incq    %r15
    jmp     .L2k
.L2kd:
    leaq    (%r13,%rsi,8), %r13
    leaq    (%r14,%rcx,8), %r14
    incq    %r12
    cmpq    %rdi, %r12
    jl      .L2i

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
