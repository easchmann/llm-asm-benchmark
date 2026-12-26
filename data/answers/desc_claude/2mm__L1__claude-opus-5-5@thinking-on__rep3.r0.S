    .text
    .globl  mm2
    .type   mm2, @function
# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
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

    vbroadcastsd %xmm0, %ymm14          # alpha
    vbroadcastsd %xmm1, %ymm15          # beta

    # ---------------- Phase 1: tmp = alpha * A * B ----------------
    movq    56(%rsp), %r10              # B
    movq    %rsi, %rbx
    andq    $-4, %rbx                   # nj rounded down to 4
    leaq    (,%rsi,8), %rbp             # nj*8 (row stride of B / tmp)
    movq    %r8, %r11                   # tmp row
    movq    %r9, %r12                   # A row
    xorq    %r13, %r13                  # i
.Lp1_i:
    # zero tmp row
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
.Lp1_zv:
    cmpq    %rbx, %rax
    jge     .Lp1_zs
    vmovupd %ymm0, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .Lp1_zv
.Lp1_zs:
    cmpq    %rsi, %rax
    jge     .Lp1_zd
    vmovsd  %xmm0, (%r11,%rax,8)
    incq    %rax
    jmp     .Lp1_zs
.Lp1_zd:
    xorq    %r14, %r14                  # k
    movq    %r10, %r15                  # B row k
.Lp1_k:
    vbroadcastsd (%r12,%r14,8), %ymm1
    xorq    %rax, %rax
.Lp1_jv:
    cmpq    %rbx, %rax
    jge     .Lp1_js
    vmulpd  (%r15,%rax,8), %ymm1, %ymm2
    vaddpd  (%r11,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .Lp1_jv
.Lp1_js:
    cmpq    %rsi, %rax
    jge     .Lp1_jd
    vmulsd  (%r15,%rax,8), %xmm1, %xmm2
    vaddsd  (%r11,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rax,8)
    incq    %rax
    jmp     .Lp1_js
.Lp1_jd:
    addq    %rbp, %r15
    incq    %r14
    cmpq    %rdx, %r14
    jl      .Lp1_k
    # scale row by alpha
    xorq    %rax, %rax
.Lp1_av:
    cmpq    %rbx, %rax
    jge     .Lp1_as
    vmulpd  (%r11,%rax,8), %ymm14, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .Lp1_av
.Lp1_as:
    cmpq    %rsi, %rax
    jge     .Lp1_ad
    vmulsd  (%r11,%rax,8), %xmm14, %xmm2
    vmovsd  %xmm2, (%r11,%rax,8)
    incq    %rax
    jmp     .Lp1_as
.Lp1_ad:
    addq    %rbp, %r11
    leaq    (%r12,%rdx,8), %r12
    incq    %r13
    cmpq    %rdi, %r13
    jl      .Lp1_i

    # ---------------- Phase 2: D = beta*D + tmp * C ----------------
    movq    64(%rsp), %r10              # C
    movq    72(%rsp), %r11              # D row
    movq    %rcx, %rbx
    andq    $-4, %rbx                   # nl rounded down to 4
    leaq    (,%rcx,8), %rbp             # nl*8
    movq    %r8, %r12                   # tmp row
    xorq    %r13, %r13                  # i
.Lp2_i:
    # scale D row by beta
    xorq    %rax, %rax
.Lp2_bv:
    cmpq    %rbx, %rax
    jge     .Lp2_bs
    vmulpd  (%r11,%rax,8), %ymm15, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .Lp2_bv
.Lp2_bs:
    cmpq    %rcx, %rax
    jge     .Lp2_bd
    vmulsd  (%r11,%rax,8), %xmm15, %xmm2
    vmovsd  %xmm2, (%r11,%rax,8)
    incq    %rax
    jmp     .Lp2_bs
.Lp2_bd:
    xorq    %r14, %r14                  # k
    movq    %r10, %r15                  # C row k
.Lp2_k:
    vbroadcastsd (%r12,%r14,8), %ymm1
    xorq    %rax, %rax
.Lp2_jv:
    cmpq    %rbx, %rax
    jge     .Lp2_js
    vmulpd  (%r15,%rax,8), %ymm1, %ymm2
    vaddpd  (%r11,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .Lp2_jv
.Lp2_js:
    cmpq    %rcx, %rax
    jge     .Lp2_jd
    vmulsd  (%r15,%rax,8), %xmm1, %xmm2
    vaddsd  (%r11,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rax,8)
    incq    %rax
    jmp     .Lp2_js
.Lp2_jd:
    addq    %rbp, %r15
    incq    %r14
    cmpq    %rsi, %r14
    jl      .Lp2_k

    addq    %rbp, %r11
    leaq    (%r12,%rsi,8), %r12
    incq    %r13
    cmpq    %rdi, %r13
    jl      .Lp2_i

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
