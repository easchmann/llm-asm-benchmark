        .text
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        # System V: rdi=tsteps, rsi=n, rdx=A, rcx=B
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r14              # tsteps
        movq    %rsi, %r15              # n
        movq    %rdx, %r8               # A
        movq    %rcx, %r9               # B

        movq    %r15, %r12
        subq    $2, %r12                # r12 = n-2  (inner trip count, >= 1)

        # Load 1/3 and broadcast into ymm1 using a memory splat
        vbroadcastsd .Lc3(%rip), %ymm1

        # Outer loop over t
1:
        # --------- sweep 1: B[i] = (A[i-1]+A[i]+A[i+1])/3, i = 1..n-2 ---------
        movq    %r12, %rcx
        cmpq    $4, %rcx
        jb      .Ls1_scalar

        movq    %rcx, %rdx
        andq    $-4, %rdx               # rdx = vector count (multiple of 4)

        xorl    %eax, %eax
.Ls1_vec:
        vmovupd     (%r8,%rax,8), %ymm0         # A[i..i+3]
        vaddpd      8(%r8,%rax,8), %ymm0, %ymm0 # + A[i+1..i+4]
        vaddpd      16(%r8,%rax,8), %ymm0, %ymm0# + A[i+2..i+5]
        vmulpd      %ymm1, %ymm0, %ymm0
        vmovupd     %ymm0, 8(%r9,%rax,8)        # B[i..i+3]
        addq    $4, %rax
        cmpq    %rdx, %rax
        jb      .Ls1_vec

        cmpq    %rdx, %rcx
        je      .Ls2_start

        # scalar tail for sweep 1
.Ls1_tail:
        vmovsd      (%r8,%rdx,8), %xmm0
        vaddsd      8(%r8,%rdx,8), %xmm0, %xmm0
        vaddsd      16(%r8,%rdx,8), %xmm0, %xmm0
        vmulsd      .Lc3(%rip), %xmm0, %xmm0
        vmovsd      %xmm0, 8(%r9,%rdx,8)
        incq    %rdx
        cmpq    %rcx, %rdx
        jb      .Ls1_tail
        jmp     .Ls2_start

.Ls1_scalar:
        xorl    %edx, %edx
        jmp     .Ls1_tail

        # --------- sweep 2: A[i] = (B[i-1]+B[i]+B[i+1])/3, i = 1..n-2 ---------
.Ls2_start:
        movq    %r12, %rcx
        cmpq    $4, %rcx
        jb      .Ls2_scalar

        movq    %rcx, %rdx
        andq    $-4, %rdx

        xorl    %eax, %eax
.Ls2_vec:
        vmovupd     (%r9,%rax,8), %ymm0
        vaddpd      8(%r9,%rax,8), %ymm0, %ymm0
        vaddpd      16(%r9,%rax,8), %ymm0, %ymm0
        vmulpd      %ymm1, %ymm0, %ymm0
        vmovupd     %ymm0, 8(%r8,%rax,8)
        addq    $4, %rax
        cmpq    %rdx, %rax
        jb      .Ls2_vec

        cmpq    %rdx, %rcx
        je      .Lnextt

.Ls2_tail:
        vmovsd      (%r9,%rdx,8), %xmm0
        vaddsd      8(%r9,%rdx,8), %xmm0, %xmm0
        vaddsd      16(%r9,%rdx,8), %xmm0, %xmm0
        vmulsd      .Lc3(%rip), %xmm0, %xmm0
        vmovsd      %xmm0, 8(%r8,%rdx,8)
        incq    %rdx
        cmpq    %rcx, %rdx
        jb      .Ls2_tail
        jmp     .Lnextt

.Ls2_scalar:
        xorl    %edx, %edx
        jmp     .Ls2_tail

.Lnextt:
        decq    %r14
        jg      1b

        vzeroupper

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .align  8
.Lc3:
        .double 0.33333333333333333333
