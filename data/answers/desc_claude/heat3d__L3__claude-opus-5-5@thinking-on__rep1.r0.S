# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Each time step does two half-steps: A -> B, then B -> A. The loop runs
# 2*tsteps half-steps and swaps the source and destination pointers after each.
#
# Per interior point, with a = src(i,j,k), the code evaluates in this order:
#   t1 = 0.125 * ((src(i+1,j,k) - 2a) + src(i-1,j,k))
#   t2 = 0.125 * ((src(i,j+1,k) - 2a) + src(i,j-1,k))
#   t3 = 0.125 * ((src(i,j,k+1) - 2a) + src(i,j,k-1))
#   dst = ((t1 + t2) + t3) + a
# No FMA is used, so every product and sum is rounded separately.

        .section .rodata
        .align 8
.Lc0125:
        .double 0.125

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
        subq    $8, %rsp

        movq    %rsi, %rax
        imulq   %rsi, %rax
        shlq    $3, %rax
        movq    %rax, (%rsp)            # s2 = n*n*8 (byte stride along i)

        leaq    -2(%rsi), %rbx
        shlq    $3, %rbx                # rbx = (n-2)*8 = bytes per interior row
        leaq    -24(%rbx), %rbp         # vector loop runs while rax < rbp

        addq    %rdi, %rdi              # number of half-steps = 2*tsteps
        vbroadcastsd .Lc0125(%rip), %ymm15

.Lstep:
        movq    $1, %r14                # i = 1
.Li:
        movq    $1, %r15                # j = 1
.Lj:
        # Byte offset of (i, j, 1): ((i*n + j)*n + 1) * 8
        movq    %r14, %rax
        imulq   %rsi, %rax
        addq    %r15, %rax
        imulq   %rsi, %rax
        leaq    8(,%rax,8), %rax

        leaq    (%rdx,%rax), %r8        # center row in src
        leaq    (%rcx,%rax), %r13       # center row in dst
        movq    %r8, %r9
        addq    (%rsp), %r9             # row at i+1
        movq    %r8, %r10
        subq    (%rsp), %r10            # row at i-1
        leaq    (%r8,%rsi,8), %r11      # row at j+1
        movq    %rsi, %r12
        shlq    $3, %r12
        negq    %r12
        addq    %r8, %r12               # row at j-1

        xorl    %eax, %eax              # rax = byte offset along k
        cmpq    %rbp, %rax
        jge     .Ltail

        # Vector loop: 4 doubles per iteration
.Lvec:
        vmovupd (%r8,%rax), %ymm0       # a
        vaddpd  %ymm0, %ymm0, %ymm1     # 2a

        vmovupd (%r9,%rax), %ymm2
        vsubpd  %ymm1, %ymm2, %ymm2
        vaddpd  (%r10,%rax), %ymm2, %ymm2
        vmulpd  %ymm15, %ymm2, %ymm2    # t1

        vmovupd (%r11,%rax), %ymm3
        vsubpd  %ymm1, %ymm3, %ymm3
        vaddpd  (%r12,%rax), %ymm3, %ymm3
        vmulpd  %ymm15, %ymm3, %ymm3    # t2

        vmovupd 8(%r8,%rax), %ymm4
        vsubpd  %ymm1, %ymm4, %ymm4
        vaddpd  -8(%r8,%rax), %ymm4, %ymm4
        vmulpd  %ymm15, %ymm4, %ymm4    # t3

        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm0, %ymm2, %ymm2
        vmovupd %ymm2, (%r13,%rax)

        addq    $32, %rax
        cmpq    %rbp, %rax
        jl      .Lvec

        # Scalar loop for the remaining elements
.Ltail:
        cmpq    %rbx, %rax
        jge     .Ljend

        vmovsd  (%r8,%rax), %xmm0
        vaddsd  %xmm0, %xmm0, %xmm1

        vmovsd  (%r9,%rax), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2
        vaddsd  (%r10,%rax), %xmm2, %xmm2
        vmulsd  %xmm15, %xmm2, %xmm2

        vmovsd  (%r11,%rax), %xmm3
        vsubsd  %xmm1, %xmm3, %xmm3
        vaddsd  (%r12,%rax), %xmm3, %xmm3
        vmulsd  %xmm15, %xmm3, %xmm3

        vmovsd  8(%r8,%rax), %xmm4
        vsubsd  %xmm1, %xmm4, %xmm4
        vaddsd  -8(%r8,%rax), %xmm4, %xmm4
        vmulsd  %xmm15, %xmm4, %xmm4

        vaddsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm4, %xmm2, %xmm2
        vaddsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%r13,%rax)

        addq    $8, %rax
        jmp     .Ltail

.Ljend:
        incq    %r15
        leaq    -1(%rsi), %rax          # loop bound n-1
        cmpq    %rax, %r15
        jl      .Lj

        incq    %r14
        cmpq    %rax, %r14
        jl      .Li

        xchgq   %rdx, %rcx              # swap source and destination
        decq    %rdi
        jnz     .Lstep

        vzeroupper
        addq    $8, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   heat3d, .-heat3d

        .section .note.GNU-stack,"",@progbits
