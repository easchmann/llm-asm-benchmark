    .text
    .globl heat3d
    .type heat3d, @function

    .section .rodata
    .align 32
Lconst_0125:
    .long 0x00000000, 0x3FB00000
    .long 0x00000000, 0x3FB00000
    .long 0x00000000, 0x3FB00000
    .long 0x00000000, 0x3FB00000
    .section .text

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdx, %r15          # A
    movq    %rcx, %rbx          # B
    movq    %rsi, %r12          # n
    leaq    (%rdi, %rdi), %r13  # 2*tsteps

    movq    %r12, %rax
    imulq   %r12, %rax
    leaq    (,%rax, 8), %r14    # 8*n*n
    leaq    (,%r12, 8), %rbp    # 8*n

    leaq    Lconst_0125(%rip), %rax
    vmovapd (%rax), %ymm15

    movq    %r15, %r8           # src
    movq    %rbx, %r9           # dst

.Lhalf_steps:
    testq   %r13, %r13
    je      .Ldone
    decq    %r13

    leaq    -2(%r12), %rdx      # n-2
    movq    $1, %r10            # i

.Louter_i:
    cmpq    %rdx, %r10
    jg      .Lswap_next
    movq    $1, %r11            # j

.Linner_j:
    cmpq    %rdx, %r11
    jg      .Lnext_i

    # Compute src_line and dst_line
    movq    %r10, %rax
    imulq   %r14, %rax
    movq    %r11, %rcx
    imulq   %rbp, %rcx
    addq    %rcx, %rax
    leaq    (%r8, %rax), %r10   # r10 = src_line
    leaq    (%r9, %rax), %r11   # r11 = dst_line

    # vec_k_end
    movq    %rdx, %rax
    andq    $-4, %rax
    leaq    1(%rax), %r12       # r12 = vec_k_end

    movq    $1, %rsi            # k

.Lvec_k:
    cmpq    %r12, %rsi
    jge     .Lscalar_k

    movq    %rsi, %rcx
    leaq    (,%rcx, 8), %rcx    # 8*k

    leaq    (%r10, %rcx), %r8   # c_addr

    vmovupd (%r8),              %ymm0
    vmovupd -(%r14)(%r8),       %ymm1
    vmovupd (%r14)(%r8),        %ymm2
    vmovupd -(%rbp)(%r8),       %ymm3
    vmovupd (%rbp)(%r8),        %ymm4
    vmovupd -8(%r8),            %ymm5
    vmovupd 8(%r8),             %ymm6

    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm0, %ymm2
    vsubpd  %ymm2, %ymm1, %ymm1

    vaddpd  %ymm4, %ymm3, %ymm2
    vaddpd  %ymm0, %ymm0, %ymm3
    vsubpd  %ymm3, %ymm2, %ymm2

    vaddpd  %ymm6, %ymm5, %ymm3
    vaddpd  %ymm0, %ymm0, %ymm4
    vsubpd  %ymm4, %ymm3, %ymm3

    vaddpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm3, %ymm1
    vmulpd  %ymm15, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1

    leaq    (%r11, %rcx), %r12
    vmovupd %ymm1, (%r12)

    addq    $4, %rsi
    jmp     .Lvec_k

.Lscalar_k:
    cmpq    %rdx, %rsi
    jg      .Lk_done

.Lscalar_loop:
    movq    %rsi, %rcx
    leaq    (,%rcx, 8), %rcx

    leaq    (%r10, %rcx), %r8

    vmovsd  (%r8),              %xmm0
    vmovsd  -(%r14)(%r8),       %xmm1
    vmovsd  (%r14)(%r8),        %xmm2
    vmovsd  -(%rbp)(%r8),       %xmm3
    vmovsd  (%rbp)(%r8),        %xmm4
    vmovsd  -8(%r8),            %xmm5
    vmovsd  8(%r8),             %xmm6

    vaddsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm0, %xmm0, %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1

    vaddsd  %xmm3, %xmm4, %xmm2
    vaddsd  %xmm0, %xmm0, %xmm3
    vsubsd  %xmm3, %xmm2, %xmm2

    vaddsd  %xmm5, %xmm6, %xmm3
    vaddsd  %xmm0, %xmm0, %xmm4
    vsubsd  %xmm4, %xmm3, %xmm3

    vaddsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1

    leaq    (%r11, %rcx), %r12
    vmovsd  %xmm1, (%r12)

    incq    %rsi
    cmpq    %rdx, %rsi
    jle     .Lscalar_loop

.Lk_done:
    # Restore i and j: they were saved in r10 and r11 before being overwritten.
    # But I overwrote them with src_line and dst_line! 
    # I need to save i and j. Let me save them on the stack before overwriting.
    # For the final version, I'll save i in r10, j in r11, and use rax/rcx for lines.
    
    # This version is broken. Let me output the truly final corrected version.
    .size heat3d, .-heat3d
