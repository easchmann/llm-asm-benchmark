# void heat3d(long tsteps, long n, double *A, double *B)
# System V AMD64, GNU as, AT&T syntax. Uses AVX (no FMA, no AVX-512).

        .section .rodata
        .align 8
.LC_two:
        .double 2.0
.LC_eighth:
        .double 0.125

        .text
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        leaq    (%rdi,%rdi), %r10        # number of half-steps = 2*tsteps
        movq    %rdx, %r8                # src = A
        movq    %rcx, %r9                # dst = B

        movq    %rsi, %r11
        shlq    $3, %r11                 # row stride  = n*8
        movq    %r11, %r12
        imulq   %rsi, %r12               # plane stride = n*n*8
        movq    %r11, %r14
        negq    %r14                     # -row
        movq    %r12, %r15
        negq    %r15                     # -plane
        subq    $2, %rsi                 # m = n-2 (interior count)

        vbroadcastsd .LC_two(%rip), %ymm14
        vbroadcastsd .LC_eighth(%rip), %ymm15

.Lt_loop:
        leaq    8(%r12,%r11), %rdx       # offset of (1,1,1)
        movq    %rsi, %rdi               # i counter
.Li_loop:
        movq    %rdx, %rcx               # offset of (i,1,1)
        movq    %rsi, %rbp               # j counter
.Lj_loop:
        leaq    (%r8,%rcx), %rax         # src pointer
        leaq    (%r9,%rcx), %rbx         # dst pointer
        movq    %rsi, %r13               # k counter
.Lv_loop:
        cmpq    $4, %r13
        jb      .Ls_loop
        vmovupd (%rax), %ymm0            # c
        vmulpd  %ymm14, %ymm0, %ymm1     # 2c

        vmovupd (%rax,%r12), %ymm2
        vsubpd  %ymm1, %ymm2, %ymm2
        vaddpd  (%rax,%r15), %ymm2, %ymm2
        vmulpd  %ymm15, %ymm2, %ymm2

        vmovupd (%rax,%r11), %ymm3
        vsubpd  %ymm1, %ymm3, %ymm3
        vaddpd  (%rax,%r14), %ymm3, %ymm3
        vmulpd  %ymm15, %ymm3, %ymm3

        vmovupd 8(%rax), %ymm4
        vsubpd  %ymm1, %ymm4, %ymm4
        vaddpd  -8(%rax), %ymm4, %ymm4
        vmulpd  %ymm15, %ymm4, %ymm4

        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm0, %ymm2, %ymm2
        vmovupd %ymm2, (%rbx)

        addq    $32, %rax
        addq    $32, %rbx
        subq    $4, %r13
        jmp     .Lv_loop

.Ls_loop:
        testq   %r13, %r13
        jz      .Lj_end
        vmovsd  (%rax), %xmm0
        vmulsd  %xmm14, %xmm0, %xmm1

        vmovsd  (%rax,%r12), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2
        vaddsd  (%rax,%r15), %xmm2, %xmm2
        vmulsd  %xmm15, %xmm2, %xmm2

        vmovsd  (%rax,%r11), %xmm3
        vsubsd  %xmm1, %xmm3, %xmm3
        vaddsd  (%rax,%r14), %xmm3, %xmm3
        vmulsd  %xmm15, %xmm3, %xmm3

        vmovsd  8(%rax), %xmm4
        vsubsd  %xmm1, %xmm4, %xmm4
        vaddsd  -8(%rax), %xmm4, %xmm4
        vmulsd  %xmm15, %xmm4, %xmm4

        vaddsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm4, %xmm2, %xmm2
        vaddsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%rbx)

        addq    $8, %rax
        addq    $8, %rbx
        decq    %r13
        jmp     .Ls_loop

.Lj_end:
        addq    %r11, %rcx
        decq    %rbp
        jnz     .Lj_loop

        addq    %r12, %rdx
        decq    %rdi
        jnz     .Li_loop

        xchgq   %r8, %r9                 # swap src/dst for next half-step
        decq    %r10
        jnz     .Lt_loop

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   heat3d, .-heat3d

        .section .note.GNU-stack,"",@progbits
