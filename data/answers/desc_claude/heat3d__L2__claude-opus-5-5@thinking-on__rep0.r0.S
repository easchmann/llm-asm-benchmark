# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

        .section .rodata
        .align 8
.LC_eighth:
        .double 0.125
.LC_two:
        .double 2.0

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
        subq    $24, %rsp

        vbroadcastsd .LC_eighth(%rip), %ymm15
        vbroadcastsd .LC_two(%rip), %ymm14

        movq    %rdx, %r10              # src = A
        movq    %rcx, %r11              # dst = B
        leaq    0(,%rsi,8), %r8         # row stride bytes = 8n
        movq    %r8, %r9
        imulq   %rsi, %r9               # plane stride bytes = 8n*n
        leaq    -32(%r8), %rbx          # vector limit = 8n-32
        leaq    -2(%rsi), %rax
        movq    %rax, 8(%rsp)           # n-2
        leaq    -8(%r8), %rsi           # scalar limit = 8n-8
        addq    %rdi, %rdi              # number of passes = 2*tsteps

.Lpass:
        movq    8(%rsp), %rax
        movq    %rax, 0(%rsp)           # i count
        leaq    (%r10,%r9), %rax
        addq    %r8, %rax               # center base (i=1,j=1,k=0)
        leaq    (%r11,%r9), %rdx
        addq    %r8, %rdx               # dst base

.Li_loop:
        movq    8(%rsp), %rbp           # j count
.Lj_loop:
        leaq    (%rax,%r9), %r12        # i+1
        movq    %rax, %r13
        subq    %r9, %r13               # i-1
        leaq    (%rax,%r8), %r14        # j+1
        movq    %rax, %r15
        subq    %r8, %r15               # j-1
        movl    $8, %ecx                # k = 1
        jmp     .Lvec_check

.Lvec_body:
        vmovupd (%rax,%rcx), %ymm0
        vmulpd  %ymm14, %ymm0, %ymm1
        vmovupd (%r12,%rcx), %ymm2
        vsubpd  %ymm1, %ymm2, %ymm2
        vaddpd  (%r13,%rcx), %ymm2, %ymm2
        vmulpd  %ymm15, %ymm2, %ymm2
        vmovupd (%r14,%rcx), %ymm3
        vsubpd  %ymm1, %ymm3, %ymm3
        vaddpd  (%r15,%rcx), %ymm3, %ymm3
        vmulpd  %ymm15, %ymm3, %ymm3
        vmovupd 8(%rax,%rcx), %ymm4
        vsubpd  %ymm1, %ymm4, %ymm4
        vaddpd  -8(%rax,%rcx), %ymm4, %ymm4
        vmulpd  %ymm15, %ymm4, %ymm4
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm0, %ymm2, %ymm2
        vmovupd %ymm2, (%rdx,%rcx)
        addq    $32, %rcx
.Lvec_check:
        cmpq    %rbx, %rcx
        jl      .Lvec_body

        jmp     .Lsc_check
.Lsc_body:
        vmovsd  (%rax,%rcx), %xmm0
        vmulsd  %xmm14, %xmm0, %xmm1
        vmovsd  (%r12,%rcx), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2
        vaddsd  (%r13,%rcx), %xmm2, %xmm2
        vmulsd  %xmm15, %xmm2, %xmm2
        vmovsd  (%r14,%rcx), %xmm3
        vsubsd  %xmm1, %xmm3, %xmm3
        vaddsd  (%r15,%rcx), %xmm3, %xmm3
        vmulsd  %xmm15, %xmm3, %xmm3
        vmovsd  8(%rax,%rcx), %xmm4
        vsubsd  %xmm1, %xmm4, %xmm4
        vaddsd  -8(%rax,%rcx), %xmm4, %xmm4
        vmulsd  %xmm15, %xmm4, %xmm4
        vaddsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm4, %xmm2, %xmm2
        vaddsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%rdx,%rcx)
        addq    $8, %rcx
.Lsc_check:
        cmpq    %rsi, %rcx
        jl      .Lsc_body

        addq    %r8, %rax
        addq    %r8, %rdx
        decq    %rbp
        jnz     .Lj_loop

        # advance to next plane: skip two boundary rows
        leaq    (%rax,%r8,2), %rax
        leaq    (%rdx,%r8,2), %rdx
        decq    0(%rsp)
        jnz     .Li_loop

        # swap src/dst
        xchgq   %r10, %r11
        decq    %rdi
        jnz     .Lpass

        vzeroupper
        addq    $24, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size heat3d, .-heat3d

        .section .note.GNU-stack,"",@progbits
