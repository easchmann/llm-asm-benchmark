# void heat3d(long tsteps, long n, double *A, double *B)
#
# Each time step does two sweeps: A -> B, then B -> A.
# For every interior point, the update is evaluated in the same order as the
# reference C expression:
#   ((0.125*((s[i+1]-2c)+s[i-1]) + 0.125*((s[j+1]-2c)+s[j-1]))
#     + 0.125*((s[k+1]-2c)+s[k-1])) + c
# The inner k loop handles 4 doubles at a time with AVX, then finishes any
# leftover elements one at a time.

        .section .rodata
        .align 8
.Lc0125:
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

        leaq    0(,%rsi,8), %r10        # r10 = row stride in bytes (n*8)
        movq    %r10, %r11
        imulq   %rsi, %r11              # r11 = plane stride in bytes (n*n*8)
        movq    %r10, %r12
        negq    %r12                    # r12 = -row
        movq    %r11, %r13
        negq    %r13                    # r13 = -plane
        leaq    -2(%rsi), %rbp          # rbp = m = n-2 (interior count)

        movq    %rdx, %r8               # r8 = src = A
        movq    %rcx, %r9
        subq    %rdx, %r9               # r9 = dst - src = B - A

        vbroadcastsd .Lc0125(%rip), %ymm15

.Ltloop:
        movl    $2, %ecx                # two sweeps per time step
.Lpass:
        leaq    8(%r8,%r10), %rsi
        addq    %r11, %rsi              # rsi = &src[1][1][1]
        movq    %rbp, %r15              # i counter
.Liloop:
        movq    %rsi, %r14              # pj = start of this plane's row 1
        movq    %rbp, %rdx              # j counter
.Ljloop:
        movq    %r14, %rax              # p = &src[i][j][1]
        movq    %rbp, %rbx              # k counter
.Lvloop:
        cmpq    $4, %rbx
        jb      .Lsloop_check
        vmovupd (%rax), %ymm0                   # c
        vaddpd  %ymm0, %ymm0, %ymm1             # 2c
        vmovupd (%rax,%r11), %ymm2
        vsubpd  %ymm1, %ymm2, %ymm2
        vaddpd  (%rax,%r13), %ymm2, %ymm2
        vmulpd  %ymm15, %ymm2, %ymm2            # t1
        vmovupd (%rax,%r10), %ymm3
        vsubpd  %ymm1, %ymm3, %ymm3
        vaddpd  (%rax,%r12), %ymm3, %ymm3
        vmulpd  %ymm15, %ymm3, %ymm3            # t2
        vmovupd 8(%rax), %ymm4
        vsubpd  %ymm1, %ymm4, %ymm4
        vaddpd  -8(%rax), %ymm4, %ymm4
        vmulpd  %ymm15, %ymm4, %ymm4            # t3
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm0, %ymm2, %ymm2
        vmovupd %ymm2, (%rax,%r9)
        addq    $32, %rax
        subq    $4, %rbx
        jmp     .Lvloop

.Lsloop_check:
        testq   %rbx, %rbx
        jz      .Ljend
.Lsloop:
        vmovsd  (%rax), %xmm0
        vaddsd  %xmm0, %xmm0, %xmm1
        vmovsd  (%rax,%r11), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2
        vaddsd  (%rax,%r13), %xmm2, %xmm2
        vmulsd  %xmm15, %xmm2, %xmm2
        vmovsd  (%rax,%r10), %xmm3
        vsubsd  %xmm1, %xmm3, %xmm3
        vaddsd  (%rax,%r12), %xmm3, %xmm3
        vmulsd  %xmm15, %xmm3, %xmm3
        vmovsd  8(%rax), %xmm4
        vsubsd  %xmm1, %xmm4, %xmm4
        vaddsd  -8(%rax), %xmm4, %xmm4
        vmulsd  %xmm15, %xmm4, %xmm4
        vaddsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm4, %xmm2, %xmm2
        vaddsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%rax,%r9)
        addq    $8, %rax
        decq    %rbx
        jnz     .Lsloop

.Ljend:
        addq    %r10, %r14
        decq    %rdx
        jnz     .Ljloop

        addq    %r11, %rsi
        decq    %r15
        jnz     .Liloop

        addq    %r9, %r8                # src = old dst
        negq    %r9                     # diff = old src - old dst
        decl    %ecx
        jnz     .Lpass

        decq    %rdi
        jnz     .Ltloop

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
