    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    pushq   %rbp
    movq    %rsp, %rbp

    cmpq    $3, %rsi
    jl      .Ldone
    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %rax           /* tsteps counter */

    movabs  $0x3FD5555555555555, %r11
    vmovq   %r11, %xmm0
    vbroadcastsd %xmm0, %ymm7   /* ymm7 = [1/3, 1/3, 1/3, 1/3] */

    movq    %rsi, %r8
    subq    $2, %r8              /* r8 = n-2 = interior point count */
    movq    %r8, %r11            /* r11 = n-2 (saved) */
    movq    %r8, %r10
    andq    $-4, %r10            /* r10 = (n-2) & ~3 = vector count */

    leaq    8(%rdx), %r12        /* r12 = &A[1] */
    leaq    8(%rcx), %r13        /* r13 = &B[1] */

.Ltime:
    /* ---- Step 1: B[i] = (A[i-1]+A[i]+A[i+1]) / 3 ---- */
    movq    %r10, %r8
    testq   %r8, %r8
    jle     .Ls1_tail
.Ls1_vec:
    subq    $4, %r8
    vmovupd -8(%r12,%r8,8), %ymm0
    vmovupd  (   %r12,%r8,8), %ymm1
    vmovupd  8(   %r12,%r8,8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%r8,8)
    testq   %r8, %r8
    jne     .Ls1_vec
.Ls1_tail:
    movq    %r11, %r8
.Ls1_sca:
    cmpq    %r10, %r8
    jle     .Ls1_done
    decq    %r8
    movsd   -8(%r12,%r8,8), %xmm0
    addsd    0(%r12,%r8,8), %xmm0
    addsd    8(%r12,%r8,8), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, (%r13,%r8,8)
    jmp     .Ls1_sca
.Ls1_done:

    /* ---- Step 2: A[i] = (B[i-1]+B[i]+B[i+1]) / 3 ---- */
    movq    %r10, %r8
    testq   %r8, %r8
    jle     .Ls2_tail
.Ls2_vec:
    subq    $4, %r8
    vmovupd -8(%r13,%r8,8), %ymm0
    vmovupd  (   %r13,%r8,8), %ymm1
    vmovupd  8(   %r13,%r8,8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%r12,%r8,8)
    testq   %r8, %r8
    jne     .Ls2_vec
.Ls2_tail:
    movq    %r11, %r8
.Ls2_sca:
    cmpq    %r10, %r8
    jle     .Ls2_done
    decq    %r8
    movsd   -8(%r13,%r8,8), %xmm0
    addsd    0(%r13,%r8,8), %xmm0
    addsd    8(%r13,%r8,8), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, (%r12,%r8,8)
    jmp     .Ls2_sca
.Ls2_done:

    decq    %rax
    jne     .Ltime

.Ldone:
    popq    %rbp
    ret
