    .section .rodata
    .p2align 3
.LC_eighth:
    .double 0.125

    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Each time step consists of an A->B sweep and a B->A sweep.
    addq    %rdi, %rdi

    # r15 = 8*n*n, the byte distance between successive i-planes.
    movq    %rsi, %r15
    imulq   %rsi, %r15
    salq    $3, %r15

    vbroadcastsd .LC_eighth(%rip), %ymm15

.Lhalf_step:
    movq    $1, %r8                    # i = 1

.Li_setup:
    # Set up the six source lines and the destination line for (i,1,0).
    leaq    0(,%rsi,8), %r10           # r10 = 8*n, one j-line
    movq    %r8, %rax
    imulq   %r15, %rax                 # i * 8*n*n
    addq    %r10, %rax                 # plus j=1 line offset

    movq    %rax, %r14
    addq    %rdx, %rax                 # centre source line
    addq    %rcx, %r14                 # destination line

    movq    %rax, %rbx
    subq    %r15, %rbx                 # line i-1
    leaq    (%rax,%r15), %rbp          # line i+1

    movq    %rax, %r12
    subq    %r10, %r12                 # line j-1
    leaq    (%rax,%r10), %r13          # line j+1

    movq    $1, %r9                    # j = 1

.Lj_row:
    # Vector k values start at 1 and end before
    # r11 = 1 + ((n-2) & -4).
    leaq    -2(%rsi), %r11
    andq    $-4, %r11
    incq    %r11
    movq    $1, %r10                   # k = 1

.Lk_vector_check:
    cmpq    %r11, %r10
    jge     .Lk_scalar_begin

    vmovupd (%rax,%r10,8), %ymm0       # centre values
    vaddpd  %ymm0, %ymm0, %ymm5        # 2*centre

    vmovupd (%rbp,%r10,8), %ymm1       # i+1
    vsubpd  %ymm5, %ymm1, %ymm1
    vmovupd (%rbx,%r10,8), %ymm2       # i-1
    vaddpd  %ymm2, %ymm1, %ymm1        # d_i

    vmovupd (%r13,%r10,8), %ymm3       # j+1
    vsubpd  %ymm5, %ymm3, %ymm3
    vmovupd (%r12,%r10,8), %ymm2       # j-1
    vaddpd  %ymm2, %ymm3, %ymm3        # d_j

    vmovupd 8(%rax,%r10,8), %ymm4      # k+1
    vsubpd  %ymm5, %ymm4, %ymm4
    vmovupd -8(%rax,%r10,8), %ymm2     # k-1
    vaddpd  %ymm2, %ymm4, %ymm4        # d_k

    vmulpd  %ymm15, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1

    vmovupd %ymm1, (%r14,%r10,8)
    addq    $4, %r10
    jmp     .Lk_vector_check

.Lk_scalar_begin:
    leaq    -1(%rsi), %r11             # scalar loop bound: n-1

.Lk_scalar_check:
    cmpq    %r11, %r10
    jge     .Lrow_done

    vmovsd  (%rax,%r10,8), %xmm0       # centre value
    vaddsd  %xmm0, %xmm0, %xmm5        # 2*centre

    vmovsd  (%rbp,%r10,8), %xmm1       # i+1
    vsubsd  %xmm5, %xmm1, %xmm1
    vmovsd  (%rbx,%r10,8), %xmm2       # i-1
    vaddsd  %xmm2, %xmm1, %xmm1        # d_i

    vmovsd  (%r13,%r10,8), %xmm3       # j+1
    vsubsd  %xmm5, %xmm3, %xmm3
    vmovsd  (%r12,%r10,8), %xmm2       # j-1
    vaddsd  %xmm2, %xmm3, %xmm3        # d_j

    vmovsd  8(%rax,%r10,8), %xmm4      # k+1
    vsubsd  %xmm5, %xmm4, %xmm4
    vmovsd  -8(%rax,%r10,8), %xmm2     # k-1
    vaddsd  %xmm2, %xmm4, %xmm4        # d_k

    vmulsd  %xmm15, %xmm1, %xmm1
    vmulsd  %xmm15, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm15, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1

    vmovsd  %xmm1, (%r14,%r10,8)
    incq    %r10
    jmp     .Lk_scalar_check

.Lrow_done:
    incq    %r9
    leaq    -1(%rsi), %r10
    cmpq    %r10, %r9
    jge     .Lj_all_done

    # Advance every line to the next j.
    leaq    0(,%rsi,8), %r10
    addq    %r10, %rax
    addq    %r10, %r14
    addq    %r10, %rbx
    addq    %r10, %rbp
    addq    %r10, %r12
    addq    %r10, %r13
    jmp     .Lj_row

.Lj_all_done:
    incq    %r8
    leaq    -1(%rsi), %r10
    cmpq    %r10, %r8
    jge     .Lhalf_step_done
    jmp     .Li_setup

.Lhalf_step_done:
    xchgq   %rdx, %rcx                 # swap source and destination
    decq    %rdi
    jnz     .Lhalf_step

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size heat3d, .-heat3d
    .section .note.GNU-stack,"",@progbits
