# void heat3d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Each time step is two sweeps: A -> B, then B -> A.
# The code runs 2*tsteps sweeps and swaps src/dst after each one.
# Each element is computed in the same order as the C code:
#   (((t1 + t2) + t3) + c)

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
        subq    $16, %rsp

        leaq    (%rdi,%rdi), %rax
        movq    %rax, (%rsp)            # sweep counter = 2*tsteps

        movq    %rsi, %r8
        shlq    $3, %r8                 # r8 = row stride in bytes (n*8)
        movq    %r8, %r9
        imulq   %rsi, %r9               # r9 = plane stride in bytes (n*n*8)

        leaq    -5(%rsi), %rdi          # rdi = n-5 (last k that starts a 4-wide vector)
        subq    $2, %rsi                # rsi = n-2 (last interior index)

        vbroadcastsd .LC_eighth(%rip), %ymm15
        vbroadcastsd .LC_two(%rip), %ymm14

        # rdx = src, rcx = dst
.Lt:
        leaq    (%rdx,%r9), %r12
        addq    %r8, %r12               # r12 = &src[1][1][0]
        leaq    (%rcx,%r9), %rbp
        addq    %r8, %rbp               # rbp = &dst[1][1][0]
        movq    %rsi, %r10              # i count = n-2
.Li:
        movq    %rsi, %r11              # j count = n-2
.Lj:
        leaq    (%r12,%r9), %r13        # i+1 neighbour row
        movq    %r12, %r14
        subq    %r9, %r14               # i-1 neighbour row
        leaq    (%r12,%r8), %r15        # j+1 neighbour row
        movq    %r12, %rbx
        subq    %r8, %rbx               # j-1 neighbour row

        movl    $1, %eax                # k = 1
        cmpq    %rdi, %rax
        jg      .Ltail
.Lvec:
        vmovupd (%r12,%rax,8), %ymm0            # c
        vmulpd  %ymm14, %ymm0, %ymm1            # 2c

        vmovupd (%r13,%rax,8), %ymm2
        vsubpd  %ymm1, %ymm2, %ymm2
        vaddpd  (%r14,%rax,8), %ymm2, %ymm2
        vmulpd  %ymm15, %ymm2, %ymm2            # t1

        vmovupd (%r15,%rax,8), %ymm3
        vsubpd  %ymm1, %ymm3, %ymm3
        vaddpd  (%rbx,%rax,8), %ymm3, %ymm3
        vmulpd  %ymm15, %ymm3, %ymm3            # t2

        vmovupd 8(%r12,%rax,8), %ymm4
        vsubpd  %ymm1, %ymm4, %ymm4
        vaddpd  -8(%r12,%rax,8), %ymm4, %ymm4
        vmulpd  %ymm15, %ymm4, %ymm4            # t3

        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm0, %ymm2, %ymm2
        vmovupd %ymm2, (%rbp,%rax,8)

        addq    $4, %rax
        cmpq    %rdi, %rax
        jle     .Lvec
.Ltail:
        cmpq    %rsi, %rax
        jg      .Ljend
.Lsc:
        vmovsd  (%r12,%rax,8), %xmm0
        vmulsd  %xmm14, %xmm0, %xmm1

        vmovsd  (%r13,%rax,8), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2
        vaddsd  (%r14,%rax,8), %xmm2, %xmm2
        vmulsd  %xmm15, %xmm2, %xmm2

        vmovsd  (%r15,%rax,8), %xmm3
        vsubsd  %xmm1, %xmm3, %xmm3
        vaddsd  (%rbx,%rax,8), %xmm3, %xmm3
        vmulsd  %xmm15, %xmm3, %xmm3

        vmovsd  8(%r12,%rax,8), %xmm4
        vsubsd  %xmm1, %xmm4, %xmm4
        vaddsd  -8(%r12,%rax,8), %xmm4, %xmm4
        vmulsd  %xmm15, %xmm4, %xmm4

        vaddsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm4, %xmm2, %xmm2
        vaddsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%rbp,%rax,8)

        incq    %rax
        cmpq    %rsi, %rax
        jle     .Lsc
.Ljend:
        addq    %r8, %r12
        addq    %r8, %rbp
        decq    %r11
        jnz     .Lj

        # skip row n-1 of this plane and row 0 of the next plane
        addq    %r8, %r12
        addq    %r8, %r12
        addq    %r8, %rbp
        addq    %r8, %rbp
        decq    %r10
        jnz     .Li

        xchgq   %rdx, %rcx              # swap src and dst
        decq    (%rsp)
        jnz     .Lt

        vzeroupper
        addq    $16, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .align  8
.LC_eighth:
        .double 0.125
.LC_two:
        .double 2.0

        .section .note.GNU-stack,"",@progbits
