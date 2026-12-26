    .text
    .globl mm2
    .type mm2, @function
# rdi=ni rsi=nj rdx=nk rcx=nl xmm0=alpha xmm1=beta r8=tmp r9=A
# stack: 8(%rsp)=B 16(%rsp)=C 24(%rsp)=D
mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    vbroadcastsd %xmm0, %ymm14          # alpha
    vbroadcastsd %xmm1, %ymm15          # beta

    # ---------------- Phase 1: tmp = alpha * A * B ----------------
    movq    56(%rsp), %rbx              # B
    leaq    -4(%rsi), %rbp              # nj-4
    xorq    %r10, %r10                  # i
    movq    %r8, %r11                   # tmp row
    movq    %r9, %r12                   # A row
.LP1_i:
    # zero tmp row
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r15, %r15
.LP1_z4:
    cmpq    %rbp, %r15
    jg      .LP1_z1
    vmovupd %ymm0, (%r11,%r15,8)
    addq    $4, %r15
    jmp     .LP1_z4
.LP1_z1:
    cmpq    %rsi, %r15
    jge     .LP1_zd
    vmovsd  %xmm0, (%r11,%r15,8)
    incq    %r15
    jmp     .LP1_z1
.LP1_zd:
    xorq    %r13, %r13                  # k
    movq    %rbx, %r14                  # B row
.LP1_k:
    vbroadcastsd (%r12,%r13,8), %ymm1
    xorq    %r15, %r15
.LP1_j4:
    cmpq    %rbp, %r15
    jg      .LP1_j1
    vmulpd  (%r14,%r15,8), %ymm1, %ymm2
    vaddpd  (%r11,%r15,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%r15,8)
    addq    $4, %r15
    jmp     .LP1_j4
.LP1_j1:
    cmpq    %rsi, %r15
    jge     .LP1_jd
    vmulsd  (%r14,%r15,8), %xmm1, %xmm2
    vaddsd  (%r11,%r15,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%r15,8)
    incq    %r15
    jmp     .LP1_j1
.LP1_jd:
    leaq    (%r14,%rsi,8), %r14
    incq    %r13
    cmpq    %rdx, %r13
    jl      .LP1_k

    # scale tmp row by alpha
    xorq    %r15, %r15
.LP1_s4:
    cmpq    %rbp, %r15
    jg      .LP1_s1
    vmulpd  (%r11,%r15,8), %ymm14, %ymm2
    vmovupd %ymm2, (%r11,%r15,8)
    addq    $4, %r15
    jmp     .LP1_s4
.LP1_s1:
    cmpq    %rsi, %r15
    jge     .LP1_sd
    vmulsd  (%r11,%r15,8), %xmm14, %xmm2
    vmovsd  %xmm2, (%r11,%r15,8)
    incq    %r15
    jmp     .LP1_s1
.LP1_sd:
    leaq    (%r11,%rsi,8), %r11
    leaq    (%r12,%rdx,8), %r12
    incq    %r10
    cmpq    %rdi, %r10
    jl      .LP1_i

    # ---------------- Phase 2: D = beta*D + tmp * C ----------------
    movq    64(%rsp), %rbx              # C
    movq    72(%rsp), %r11              # D row
    movq    %r8, %r12                   # tmp row
    leaq    -4(%rcx), %rbp              # nl-4
    xorq    %r10, %r10                  # i
.LP2_i:
    # scale D row by beta
    xorq    %r15, %r15
.LP2_s4:
    cmpq    %rbp, %r15
    jg      .LP2_s1
    vmulpd  (%r11,%r15,8), %ymm15, %ymm2
    vmovupd %ymm2, (%r11,%r15,8)
    addq    $4, %r15
    jmp     .LP2_s4
.LP2_s1:
    cmpq    %rcx, %r15
    jge     .LP2_sd
    vmulsd  (%r11,%r15,8), %xmm15, %xmm2
    vmovsd  %xmm2, (%r11,%r15,8)
    incq    %r15
    jmp     .LP2_s1
.LP2_sd:
    xorq    %r13, %r13                  # k over nj
    movq    %rbx, %r14                  # C row
.LP2_k:
    vbroadcastsd (%r12,%r13,8), %ymm1
    xorq    %r15, %r15
.LP2_j4:
    cmpq    %rbp, %r15
    jg      .LP2_j1
    vmulpd  (%r14,%r15,8), %ymm1, %ymm2
    vaddpd  (%r11,%r15,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%r15,8)
    addq    $4, %r15
    jmp     .LP2_j4
.LP2_j1:
    cmpq    %rcx, %r15
    jge     .LP2_jd
    vmulsd  (%r14,%r15,8), %xmm1, %xmm2
    vaddsd  (%r11,%r15,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%r15,8)
    incq    %r15
    jmp     .LP2_j1
.LP2_jd:
    leaq    (%r14,%rcx,8), %r14
    incq    %r13
    cmpq    %rsi, %r13
    jl      .LP2_k

    leaq    (%r11,%rcx,8), %r11
    leaq    (%r12,%rsi,8), %r12
    incq    %r10
    cmpq    %rdi, %r10
    jl      .LP2_i

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
