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
    subq    $8, %rsp                # one scratch slot

    addq    %rdi, %rdi              # rdi = 2*tsteps half-steps
    movq    %rsi, %r15
    imulq   %rsi, %r15              # n*n
    shlq    $3, %r15                # r15 = 8*n*n (bytes per i-plane)
    leaq    -1(%rsi), %rax
    movq    %rax, (%rsp)            # slot: n-1, the loop bound for i, j, k
    leaq    -2(%rsi), %r11
    andq    $-4, %r11
    incq    %r11                    # r11 = 1 + ((n-2) & -4), end of vector part over k
    vbroadcastsd .LC0(%rip), %ymm15 # 0.125

.Lhalfstep:                         # rdx = source, rcx = destination
    movl    $1, %r8d                # i = 1
.Li:
    cmpq    (%rsp), %r8             # i - (n-1)
    jge     .Li_end
    movl    $1, %r9d                # j = 1
.Lj:
    cmpq    (%rsp), %r9
    jge     .Lj_end

    # line pointers for row (i, j)
    movq    %r8, %rax
    imulq   %r15, %rax              # i * 8*n*n
    movq    %rsi, %r10
    shlq    $3, %r10                # 8*n
    movq    %r9, %rbx
    imulq   %r10, %rbx              # j * 8*n
    addq    %rbx, %rax              # byte offset of (i, j, 0)
    leaq    (%rcx,%rax), %r14       # r14 = destination line
    addq    %rdx, %rax              # rax = source line
    movq    %rax, %rbx
    subq    %r15, %rbx              # rbx = line i-1
    movq    %rax, %rbp
    addq    %r15, %rbp              # rbp = line i+1
    movq    %rax, %r12
    subq    %r10, %r12              # r12 = line j-1
    movq    %rax, %r13
    addq    %r10, %r13              # r13 = line j+1
    movl    $1, %r10d               # k = 1

.Lk_vec:                            # vector part: 4 points at a time
    cmpq    %r11, %r10
    jge     .Lk_scalar
    vmovupd (%rax,%r10,8), %ymm0        # c
    vaddpd  %ymm0, %ymm0, %ymm1         # 2c
    vmovupd (%rbp,%r10,8), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rbx,%r10,8), %ymm2, %ymm2     # d_i
    vmovupd (%r13,%r10,8), %ymm3
    vsubpd  %ymm1, %ymm3, %ymm3
    vaddpd  (%r12,%r10,8), %ymm3, %ymm3     # d_j
    vmovupd 8(%rax,%r10,8), %ymm4
    vsubpd  %ymm1, %ymm4, %ymm4
    vaddpd  -8(%rax,%r10,8), %ymm4, %ymm4   # d_k
    vaddpd  %ymm3, %ymm2, %ymm5             # d_i + d_j
    vaddpd  %ymm4, %ymm5, %ymm5             # (d_i + d_j) + d_k
    vmulpd  %ymm15, %ymm5, %ymm5            # 0.125 * sum
    vaddpd  %ymm0, %ymm5, %ymm5             # c + 0.125 * sum
    vmovupd %ymm5, (%r14,%r10,8)
    addq    $4, %r10
    jmp     .Lk_vec

.Lk_scalar:                         # scalar tail
    cmpq    (%rsp), %r10
    jge     .Lk_end
    vmovsd  (%rax,%r10,8), %xmm0        # c
    vaddsd  %xmm0, %xmm0, %xmm1         # 2c
    vmovsd  (%rbp,%r10,8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rbx,%r10,8), %xmm2, %xmm2     # d_i
    vmovsd  (%r13,%r10,8), %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%r12,%r10,8), %xmm3, %xmm3     # d_j
    vmovsd  8(%rax,%r10,8), %xmm4
    vsubsd  %xmm1, %xmm4, %xmm4
    vaddsd  -8(%rax,%r10,8), %xmm4, %xmm4   # d_k
    vaddsd  %xmm3, %xmm2, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmulsd  %xmm15, %xmm5, %xmm5
    vaddsd  %xmm0, %xmm5, %xmm5
    vmovsd  %xmm5, (%r14,%r10,8)
    incq    %r10
    jmp     .Lk_scalar
.Lk_end:
    incq    %r9
    jmp     .Lj
.Lj_end:
    incq    %r8
    jmp     .Li
.Li_end:
    movq    %rdx, %rax              # swap source and destination
    movq    %rcx, %rdx
    movq    %rax, %rcx
    decq    %rdi
    jne     .Lhalfstep

    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    vzeroupper
    ret
    .size   heat3d, .-heat3d

    .section .rodata
    .align 8
.LC0:
    .double 0.125

    .section .note.GNU-stack,"",@progbits
