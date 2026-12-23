    .text
    .globl  heat3d
    .type   heat3d, @function
heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rsi, %rax
    imulq   %rsi, %rax
    leaq    0(,%rax,8), %r15          # r15 = 8 * n * n (bytes per i-plane)

    leaq    (%rdi,%rdi), %rdi         # rdi = 2 * tsteps (half-step count)

    vbroadcastsd .LC0(%rip), %ymm15   # 0.125 in all lanes

.Lhalfstep:
    movq    $1, %r8                   # i = 1
.Li_loop:
    leaq    -1(%rsi), %rax
    cmpq    %rax, %r8
    jge     .Li_done                  # while i < n-1
    movq    $1, %r9                   # j = 1
.Lj_loop:
    leaq    -1(%rsi), %rax
    cmpq    %rax, %r9
    jge     .Lj_done                  # while j < n-1

    # element offset (i*n + j)*n
    movq    %r8,  %rax
    imulq   %rsi, %rax
    addq    %r9,  %rax
    imulq   %rsi, %rax
    movq    %rax, %r14
    leaq    (%rdx,%r14,8), %rax       # rax = src  line (i, j, *)
    leaq    (%rcx,%r14,8), %r14       # r14 = dst  line (i, j, *)

    movq    %rax, %rbx
    subq    %r15, %rbx                # rbx = line (i-1, j, *)
    leaq    (%rax,%r15), %rbp         # rbp = line (i+1, j, *)

    leaq    0(,%rsi,8), %r13          # 8*n
    movq    %rax, %r12
    subq    %r13, %r12                # r12 = line (i, j-1, *)
    addq    %rax, %r13                # r13 = line (i, j+1, *)

    # vector limit: r11 = 1 + ((n-2) & -4)
    leaq    -2(%rsi), %r11
    andq    $-4, %r11
    incq    %r11

    movq    $1, %r10                  # k = 1
.Lvec_loop:
    cmpq    %r11, %r10
    jge     .Lscalar_prep

    vmovupd (%rax,%r10,8), %ymm0      # c  = centre
    vaddpd  %ymm0, %ymm0, %ymm1       # cc = c + c

    vmovupd (%rbp,%r10,8), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rbx,%r10,8), %ymm2, %ymm2     # d_i = (i+1) - cc + (i-1)

    vmovupd (%r13,%r10,8), %ymm3
    vsubpd  %ymm1, %ymm3, %ymm3
    vaddpd  (%r12,%r10,8), %ymm3, %ymm3     # d_j = (j+1) - cc + (j-1)

    vmovupd 8(%rax,%r10,8), %ymm4
    vsubpd  %ymm1, %ymm4, %ymm4
    vaddpd  -8(%rax,%r10,8), %ymm4, %ymm4   # d_k = (k+1) - cc + (k-1)

    vmulpd  %ymm15, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm4, %ymm4

    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0       # c + 0.125*d_i + 0.125*d_j + 0.125*d_k

    vmovupd %ymm0, (%r14,%r10,8)

    addq    $4, %r10
    jmp     .Lvec_loop

.Lscalar_prep:
    leaq    -1(%rsi), %r11            # scalar limit n-1
.Lscalar_loop:
    cmpq    %r11, %r10
    jge     .Lk_done

    vmovsd  (%rax,%r10,8), %xmm0      # c
    vaddsd  %xmm0, %xmm0, %xmm1       # cc

    vmovsd  (%rbp,%r10,8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rbx,%r10,8), %xmm2, %xmm2     # d_i

    vmovsd  (%r13,%r10,8), %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%r12,%r10,8), %xmm3, %xmm3     # d_j

    vmovsd  8(%rax,%r10,8), %xmm4
    vsubsd  %xmm1, %xmm4, %xmm4
    vaddsd  -8(%rax,%r10,8), %xmm4, %xmm4   # d_k

    vmulsd  %xmm15, %xmm2, %xmm2
    vmulsd  %xmm15, %xmm3, %xmm3
    vmulsd  %xmm15, %xmm4, %xmm4

    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0

    vmovsd  %xmm0, (%r14,%r10,8)

    incq    %r10
    jmp     .Lscalar_loop

.Lk_done:
    incq    %r9
    jmp     .Lj_loop
.Lj_done:
    incq    %r8
    jmp     .Li_loop
.Li_done:
    # swap source and destination
    movq    %rdx, %rax
    movq    %rcx, %rdx
    movq    %rax, %rcx

    subq    $1, %rdi
    jne     .Lhalfstep

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   heat3d, .-heat3d

    .section .rodata
    .align 8
.LC0:
    .double 0.125

    .section .note.GNU-stack,"",@progbits
