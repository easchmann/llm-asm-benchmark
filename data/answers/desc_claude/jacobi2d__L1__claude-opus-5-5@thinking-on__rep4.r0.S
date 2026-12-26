# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
# Order of operations in each sum: ((((c + left) + right) + down) + up) * 0.2

        .section .rodata
        .align 8
.Lc02:
        .double 0.2

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function

# One full sweep: dst[i][j] = 0.2*(src[i][j]+src[i][j-1]+src[i][j+1]+src[i+1][j]+src[i-1][j])
.macro SWEEP src, dst
        movq    \dst, %r12
        subq    \src, %r12              # r12 = dst - src (byte offset)
        leaq    (\src,%r8), %rbx        # rbx = &src[1][0]
        movq    %rsi, %r9               # rows remaining = n-2
1:
        leaq    8(%rbx), %rax           # rax = &src[i][1]
        movq    %rsi, %r10              # cols remaining = n-2
        cmpq    $4, %r10
        jb      3f
2:
        vmovupd (%rax), %ymm0
        vaddpd  -8(%rax), %ymm0, %ymm0
        vaddpd  8(%rax), %ymm0, %ymm0
        vaddpd  (%rax,%r8), %ymm0, %ymm0
        vaddpd  (%rax,%r11), %ymm0, %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%rax,%r12)
        addq    $32, %rax
        subq    $4, %r10
        cmpq    $4, %r10
        jae     2b
3:
        testq   %r10, %r10
        jz      5f
4:
        vmovsd  (%rax), %xmm0
        vaddsd  -8(%rax), %xmm0, %xmm0
        vaddsd  8(%rax), %xmm0, %xmm0
        vaddsd  (%rax,%r8), %xmm0, %xmm0
        vaddsd  (%rax,%r11), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%rax,%r12)
        addq    $8, %rax
        decq    %r10
        jnz     4b
5:
        addq    %r8, %rbx
        decq    %r9
        jnz     1b
.endm

jacobi2d:
        pushq   %rbx
        pushq   %r12

        leaq    0(,%rsi,8), %r8         # r8 = row stride in bytes
        movq    %r8, %r11
        negq    %r11                    # r11 = -stride
        subq    $2, %rsi                # rsi = n-2 (interior count)
        vbroadcastsd .Lc02(%rip), %ymm15

        testq   %rdi, %rdi
        jle     .Ldone
.Ltloop:
        SWEEP   %rdx, %rcx              # B <- f(A)
        SWEEP   %rcx, %rdx              # A <- f(B)
        decq    %rdi
        jnz     .Ltloop

.Ldone:
        vzeroupper
        popq    %r12
        popq    %rbx
        ret

        .size   jacobi2d, .-jacobi2d
        .section .note.GNU-stack,"",@progbits
