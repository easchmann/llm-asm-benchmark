# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
        .text
        .globl  syrk
        .type   syrk, @function
syrk:
        pushq   %rbx
        pushq   %r12

        leaq    0(,%rsi,8), %rbx        # rbx = row stride of A in bytes (m*8)
        movq    %rdx, %r12              # r12 = pointer to current row of C
        movq    %rsi, %rdx
        andq    $-4, %rdx               # rdx = m rounded down to a multiple of 4
        movq    %rcx, %r10              # r10 = Ai (row i of A)
        xorq    %r8, %r8                # i = 0

.Li_loop:
        movq    %rcx, %r11              # r11 = Aj (row j of A), start at row 0
        xorq    %r9, %r9                # j = 0

.Lj_loop:
        vxorpd  %ymm2, %ymm2, %ymm2     # vector accumulator
        xorq    %rax, %rax              # k = 0

.Lk4_loop:
        cmpq    %rdx, %rax
        jae     .Lk4_done
        vmovupd (%r10,%rax,8), %ymm3
        vmovupd (%r11,%rax,8), %ymm4
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        addq    $4, %rax
        jmp     .Lk4_loop

.Lk4_done:
        # horizontal sum of ymm2 into xmm2 (low)
        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2

.Lk1_loop:
        cmpq    %rsi, %rax
        jae     .Lk1_done
        vmovsd  (%r10,%rax,8), %xmm3
        vmulsd  (%r11,%rax,8), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        incq    %rax
        jmp     .Lk1_loop

.Lk1_done:
        vmulsd  %xmm0, %xmm2, %xmm2             # alpha * sum
        vmulsd  (%r12,%r9,8), %xmm1, %xmm3      # beta * C[i][j]
        vaddsd  %xmm2, %xmm3, %xmm3
        vmovsd  %xmm3, (%r12,%r9,8)

        addq    %rbx, %r11              # next row j of A
        incq    %r9
        cmpq    %r8, %r9
        jbe     .Lj_loop                # while j <= i

        addq    %rbx, %r10              # next row i of A
        leaq    (%r12,%rdi,8), %r12     # next row of C
        incq    %r8
        cmpq    %rdi, %r8
        jb      .Li_loop

        vzeroupper
        popq    %r12
        popq    %rbx
        ret
        .size   syrk, .-syrk
        .section .note.GNU-stack,"",@progbits
