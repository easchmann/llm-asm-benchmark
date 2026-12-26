    .text
    .globl mm2
    .type mm2, @function
# rdi=ni rsi=nj rdx=nk rcx=nl xmm0=alpha xmm1=beta r8=tmp r9=A
# stack: B, C, D
mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    56(%rsp), %r10          # B
    vbroadcastsd %xmm0, %ymm0       # alpha
    vbroadcastsd %xmm1, %ymm1       # beta

    # ---------- Phase 1: tmp = alpha * A * B ----------
    leaq    (,%rsi,8), %r11         # nj*8
    movq    %rsi, %rbp
    andq    $-4, %rbp               # nj & ~3
    movq    %r8, %r12               # tmp row
    movq    %r9, %r13               # A row
    xorl    %ebx, %ebx              # i
.Lp1_i:
    # zero tmp row
    xorl    %eax, %eax
.Lp1_zero:
    movq    $0, (%r12,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lp1_zero

    xorl    %r14d, %r14d            # k
    movq    %r10, %r15              # B row
.Lp1_k:
    vmulsd  (%r13,%r14,8), %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2
    xorl    %eax, %eax
.Lp1_jv:
    cmpq    %rbp, %rax
    jge     .Lp1_jt
    vmulpd  (%r15,%rax,8), %ymm2, %ymm3
    vaddpd  (%r12,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r12,%rax,8)
    addq    $4, %rax
    jmp     .Lp1_jv
.Lp1_jt:
    cmpq    %rsi, %rax
    jge     .Lp1_jdone
    vmulsd  (%r15,%rax,8), %xmm2, %xmm3
    vaddsd  (%r12,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r12,%rax,8)
    incq    %rax
    jmp     .Lp1_jt
.Lp1_jdone:
    addq    %r11, %r15
    incq    %r14
    cmpq    %rdx, %r14
    jl      .Lp1_k

    addq    %r11, %r12
    leaq    (%r13,%rdx,8), %r13
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .Lp1_i

    # ---------- Phase 2: D = beta*D + tmp*C ----------
    movq    64(%rsp), %r10          # C
    movq    72(%rsp), %r13          # D row
    leaq    (,%rsi,8), %rdx         # nj*8
    leaq    (,%rcx,8), %r11         # nl*8
    movq    %rcx, %rbp
    andq    $-4, %rbp               # nl & ~3
    movq    %r8, %r12               # tmp row
    xorl    %ebx, %ebx              # i
.Lp2_i:
    # scale D row by beta
    xorl    %eax, %eax
.Lp2_sv:
    cmpq    %rbp, %rax
    jge     .Lp2_st
    vmulpd  (%r13,%rax,8), %ymm1, %ymm3
    vmovupd %ymm3, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lp2_sv
.Lp2_st:
    cmpq    %rcx, %rax
    jge     .Lp2_sdone
    vmulsd  (%r13,%rax,8), %xmm1, %xmm3
    vmovsd  %xmm3, (%r13,%rax,8)
    incq    %rax
    jmp     .Lp2_st
.Lp2_sdone:
    xorl    %r14d, %r14d            # j
    movq    %r10, %r15              # C row
.Lp2_j:
    vbroadcastsd (%r12,%r14,8), %ymm2
    xorl    %eax, %eax
.Lp2_lv:
    cmpq    %rbp, %rax
    jge     .Lp2_lt
    vmulpd  (%r15,%rax,8), %ymm2, %ymm3
    vaddpd  (%r13,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lp2_lv
.Lp2_lt:
    cmpq    %rcx, %rax
    jge     .Lp2_ldone
    vmulsd  (%r15,%rax,8), %xmm2, %xmm3
    vaddsd  (%r13,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r13,%rax,8)
    incq    %rax
    jmp     .Lp2_lt
.Lp2_ldone:
    addq    %r11, %r15
    incq    %r14
    cmpq    %rsi, %r14
    jl      .Lp2_j

    addq    %rdx, %r12
    addq    %r11, %r13
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .Lp2_i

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
