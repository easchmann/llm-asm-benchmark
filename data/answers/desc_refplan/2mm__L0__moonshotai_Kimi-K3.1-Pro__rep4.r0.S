.text
.globl mm2
.type mm2, @function
mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    56(%rsp), %r10          # B
    movq    64(%rsp), %r11          # C
    movq    72(%rsp), %r12          # D

    # Phase 1: tmp = alpha * A * B.
    movq    %r8, %r13               # current tmp row
    movq    %r9, %r14               # current A row
    movq    %rsi, %r9
    andq    $-4, %r9                # nj rounded down to a multiple of 4
    xorl    %ebx, %ebx              # i = 0

.Lp1_row:
    # Clear the current tmp row.
    vxorpd  %ymm2, %ymm2, %ymm2
    xorl    %eax, %eax              # j = 0

.Lp1_zero_vector:
    cmpq    %r9, %rax
    jge     .Lp1_zero_scalar
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lp1_zero_vector

.Lp1_zero_scalar:
    cmpq    %rsi, %rax
    jge     .Lp1_zero_done
    movq    $0, (%r13,%rax,8)
    incq    %rax
    jmp     .Lp1_zero_scalar

.Lp1_zero_done:
    xorl    %ebp, %ebp              # k = 0
    movq    %r10, %r15              # row k of B

.Lp1_k:
    # Broadcast alpha * A[i][k].
    vmovsd  (%r14,%rbp,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    xorl    %eax, %eax              # j = 0

.Lp1_vector:
    cmpq    %r9, %rax
    jge     .Lp1_scalar
    vmovupd (%r15,%rax,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vmovupd (%r13,%rax,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lp1_vector

.Lp1_scalar:
    cmpq    %rsi, %rax
    jge     .Lp1_j_done
    vmovsd  (%r15,%rax,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vmovsd  (%r13,%rax,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r13,%rax,8)
    incq    %rax
    jmp     .Lp1_scalar

.Lp1_j_done:
    incq    %rbp
    leaq    (%r15,%rsi,8), %r15     # next row of B
    cmpq    %rdx, %rbp
    jl      .Lp1_k

    incq    %rbx
    leaq    (%r13,%rsi,8), %r13     # next tmp row
    leaq    (%r14,%rdx,8), %r14     # next A row
    cmpq    %rdi, %rbx
    jl      .Lp1_row

    # Phase 2: D = beta * D + tmp * C.
    movq    %r8, %r13               # current tmp row
    movq    %r12, %r14              # current D row
    movq    %rcx, %r9
    andq    $-4, %r9                # nl rounded down to a multiple of 4
    xorl    %ebx, %ebx              # i = 0
    vbroadcastsd %xmm1, %ymm3       # beta in all four lanes

.Lp2_row:
    # Scale the current D row by beta.
    xorl    %eax, %eax              # l = 0

.Lp2_scale_vector:
    cmpq    %r9, %rax
    jge     .Lp2_scale_scalar
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .Lp2_scale_vector

.Lp2_scale_scalar:
    cmpq    %rcx, %rax
    jge     .Lp2_scale_done
    vmovsd  (%r14,%rax,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    incq    %rax
    jmp     .Lp2_scale_scalar

.Lp2_scale_done:
    xorl    %ebp, %ebp              # j = 0
    movq    %r11, %r15              # row j of C

.Lp2_j:
    vbroadcastsd (%r13,%rbp,8), %ymm2
    xorl    %eax, %eax              # l = 0

.Lp2_vector:
    cmpq    %r9, %rax
    jge     .Lp2_scalar
    vmovupd (%r15,%rax,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vmovupd (%r14,%rax,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .Lp2_vector

.Lp2_scalar:
    cmpq    %rcx, %rax
    jge     .Lp2_l_done
    vmovsd  (%r15,%rax,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vmovsd  (%r14,%rax,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r14,%rax,8)
    incq    %rax
    jmp     .Lp2_scalar

.Lp2_l_done:
    incq    %rbp
    leaq    (%r15,%rcx,8), %r15     # next row of C
    cmpq    %rsi, %rbp
    jl      .Lp2_j

    incq    %rbx
    leaq    (%r13,%rsi,8), %r13     # next tmp row
    leaq    (%r14,%rcx,8), %r14     # next D row
    cmpq    %rdi, %rbx
    jl      .Lp2_row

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
