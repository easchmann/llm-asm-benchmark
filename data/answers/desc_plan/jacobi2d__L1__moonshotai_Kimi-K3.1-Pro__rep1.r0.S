        .section .rodata
        .align 8
.LC0:
        .double 0.2

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        testq   %rdi, %rdi
        jle     .Lreturn
        cmpq    $2, %rsi
        jle     .Lreturn

        movq    %rdi, %r12              # remaining time steps
        movq    %rsi, %rbx              # n
        leaq    0(,%rsi,8), %rbp        # row stride S = 8*n
        movq    %rdx, %r13              # original A
        movq    %rcx, %r14              # original B
        movq    %rbp, %rcx
        negq    %rcx                    # -S

        vbroadcastsd .LC0(%rip), %ymm5

.Ltime_step:
        movq    %r13, %rsi              # source = A
        movq    %r14, %rdi              # destination = B
        movl    $2, %r15d               # two sweeps per time step

.Lsweep:
        leaq    8(%rsi,%rbp), %r8       # source (1,1)
        leaq    8(%rdi,%rbp), %r9       # destination (1,1)
        leaq    -2(%rbx), %r10          # n-2 interior rows

.Lrow:
        movq    %r8, %rax               # working source pointer P
        movq    %r9, %rdx               # working destination pointer D
        leaq    -2(%rbx), %r11          # n-2 interior columns

.Lvector_check:
        cmpq    $4, %r11
        jb      .Lscalar_check

        vmovupd (%rax), %ymm0           # center
        vmovupd -8(%rax), %ymm1         # left
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd 8(%rax), %ymm2          # right
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd (%rax,%rbp), %ymm3      # below
        vaddpd  %ymm3, %ymm0, %ymm0
        vmovupd (%rax,%rcx), %ymm4      # above
        vaddpd  %ymm4, %ymm0, %ymm0
        vmulpd  %ymm5, %ymm0, %ymm0
        vmovupd %ymm0, (%rdx)

        addq    $32, %rax
        addq    $32, %rdx
        subq    $4, %r11
        jmp     .Lvector_check

.Lscalar_check:
        testq   %r11, %r11
        jz      .Lrow_done

.Lscalar_loop:
        vmovsd  (%rax), %xmm0           # center
        vmovsd  -8(%rax), %xmm1         # left
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  8(%rax), %xmm2          # right
        vaddsd  %xmm2, %xmm0, %xmm0
        vmovsd  (%rax,%rbp), %xmm3      # below
        vaddsd  %xmm3, %xmm0, %xmm0
        vmovsd  (%rax,%rcx), %xmm4      # above
        vaddsd  %xmm4, %xmm0, %xmm0
        vmulsd  %xmm5, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdx)

        addq    $8, %rax
        addq    $8, %rdx
        decq    %r11
        jnz     .Lscalar_loop

.Lrow_done:
        addq    %rbp, %r8
        addq    %rbp, %r9
        decq    %r10
        jnz     .Lrow

        xchgq   %rsi, %rdi              # A->B, then B->A
        decq    %r15
        jnz     .Lsweep

        decq    %r12
        jnz     .Ltime_step

.Lreturn:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   jacobi2d, .-jacobi2d

        .section .note.GNU-stack,"",@progbits
