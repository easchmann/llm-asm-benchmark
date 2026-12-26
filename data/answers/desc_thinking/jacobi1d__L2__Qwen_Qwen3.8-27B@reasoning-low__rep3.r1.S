.globl jacobi1d
.text

.section .rodata
.align 32
.Lone_third_ymm:
    .quad 0x3FD5555555555555
    .quad 0x3FD5555555555555
    .quad 0x3FD5555555555555
    .quad 0x3FD5555555555555
.Lone_third_sd:
    .quad 0x3FD5555555555555

.text

.type jacobi1d, @function
jacobi1d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq    %rdi, %r14            # r14 = tsteps
    movq    %rsi, %r15            # r15 = n
    movq    %rdx, %rbx            # rbx = A_base
    movq    %rcx, %r13            # r13 = B_base

    # vec_count = (n-2)/4, rem = (n-2)%4
    leaq    -2(%rsi), %r12
    movq    %r12, %rax
    shrq    $2, %rax
    movq    %rax, %r8             # r8 = vec_count
    andl    $3, %r12d             # r12 = rem

    vmovapd .Lone_third_ymm(%rip), %ymm0

.Louter:
    # ===== Phase 1: B[i] = (A[i-1]+A[i]+A[i+1])/3 for i=1..n-2 =====
    leaq    8(%rbx), %rax         # &A[1]
    leaq    16(%rbx), %r9         # &A[2]
    leaq    8(%r13), %r10         # &B[1]
    movq    %rbx, %rdx            # &A[0]
    movq    %r8, %rcx
    testq   %rcx, %rcx
    jz      .Lp1schk

.Lp1v:
        vmovupd (%rdx), %ymm1
        vmovupd (%rax), %ymm2
        vmovupd (%r9), %ymm3
        vaddpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm3, %ymm1, %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%r10)
        addq    $32, %rdx
        addq    $32, %rax
        addq    $32, %r9
        addq    $32, %r10
        decq    %rcx
        jnz     .Lp1v
.Lp1schk:
    movq    %r12, %rcx
    testq   %rcx, %rcx
    jz      .Lp1done

.Lp1s:
        movsd   (%rdx), %xmm1
        addsd   (%rax), %xmm1
        addsd   (%r9), %xmm1
        mulsd   .Lone_third_sd(%rip), %xmm1
        movsd   %xmm1, (%r10)
        addq    $8, %rdx
        addq    $8, %rax
        addq    $8, %r9
        addq    $8, %r10
        decq    %rcx
        jnz     .Lp1s
.Lp1done:

    # ===== Phase 2: A[i] = (B[i-1]+B[i]+B[i+1])/3 for i=1..n-2 =====
    leaq    8(%r13), %rax         # &B[1]
    leaq    16(%r13), %r9         # &B[2]
    leaq    8(%rbx), %r10         # &A[1]
    movq    %r13, %rdx            # &B[0]
    movq    %r8, %rcx
    testq   %rcx, %rcx
    jz      .Lp2schk

.Lp2v:
        vmovupd (%rdx), %ymm1
        vmovupd (%rax), %ymm2
        vmovupd (%r9), %ymm3
        vaddpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm3, %ymm1, %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%r10)
        addq    $32, %rdx
        addq    $32, %rax
        addq    $32, %r9
        addq    $32, %r10
        decq    %rcx
        jnz     .Lp2v
.Lp2schk:
    movq    %r12, %rcx
    testq   %rcx, %rcx
    jz      .Lp2done

.Lp2s:
        movsd   (%rdx), %xmm1
        addsd   (%rax), %xmm1
        addsd   (%r9), %xmm1
        mulsd   .Lone_third_sd(%rip), %xmm1
        movsd   %xmm1, (%r10)
        addq    $8, %rdx
        addq    $8, %rax
        addq    $8, %r9
        addq    $8, %r10
        decq    %rcx
        jnz     .Lp2s
.Lp2done:

    decq    %r14
    jnz     .Louter

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size jacobi1d, .-jacobi1d
