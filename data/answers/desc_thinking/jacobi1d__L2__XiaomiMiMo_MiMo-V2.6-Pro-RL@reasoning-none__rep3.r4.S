    .section .rodata
    .align 8
.Lthree:
    .quad 0x4008000000000000     /* 3.0 */

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    /* args: rdi=tsteps, rsi=n, rdx=A, rcx=B                          */
    /* Use ONLY caller-saved registers (rax, rcx, rdx, rsi, rdi,      */
    /* r8-r11) so we never touch callee-saved ones. No stack frame.   */

    /* Emit vzeroupper up-front is not needed since we do not return
       from inside a ymm-heavy path before ret, but we will still
       keep everything consistent below. */

    testq   %rdi, %rdi
    jle     .Ldone
    cmpq    $3, %rsi
    jl      .Ldone

    movq    %rdi, %rax           /* rax = tsteps counter */

    movq    %rsi, %r8
    subq    $2, %r8              /* r8 = n-2 (interior count) */

    movq    %r8, %r9
    andq    $-4, %r9             /* r9 = (n-2) & ~3 = vector count */

    leaq    8(%rdx), %rdi        /* rdi = &A[1] */
    leaq    8(%rcx), %rsi        /* rsi = &B[1] */

    vbroadcastsd .Lthree(%rip), %ymm7   /* ymm7 = [3.0 x 4] */

.Ltime:
    /* ---- Step 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ---- */
    movq    %r9, %r10
    testq   %r10, %r10
    jle     .Ls1_tail
.Ls1_vec:
    subq    $4, %r10
    vmovupd -8(%rdi,%r10,8), %ymm0   /* A[i-1..i+2] */
    vmovupd  0(%rdi,%r10,8), %ymm1   /* A[i ..i+3]  */
    vmovupd  8(%rdi,%r10,8), %ymm2   /* A[i+1..i+4] */
    vaddpd  %ymm1, %ymm0, %ymm0      /* A[i-1]+A[i]  */
    vaddpd  %ymm2, %ymm0, %ymm0      /* +A[i+1]      */
    vdivpd  %ymm7, %ymm0, %ymm0      /* / 3          */
    vmovupd %ymm0, (%rsi,%r10,8)     /* B[i..i+3]    */
    testq   %r10, %r10
    jne     .Ls1_vec
.Ls1_tail:
    movq    %r8, %r10
.Ls1_sca:
    cmpq    %r9, %r10
    jle     .Ls1_done
    decq    %r10
    movsd   -8(%rdi,%r10,8), %xmm0
    addsd    0(%rdi,%r10,8), %xmm0
    addsd    8(%rdi,%r10,8), %xmm0
    divsd   %xmm7, %xmm0
    movsd   %xmm0, (%rsi,%r10,8)
    jmp     .Ls1_sca
.Ls1_done:

    /* ---- Step 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ---- */
    movq    %r9, %r10
    testq   %r10, %r10
    jle     .Ls2_tail
.Ls2_vec:
    subq    $4, %r10
    vmovupd -8(%rsi,%r10,8), %ymm0
    vmovupd  0(%rsi,%r10,8), %ymm1
    vmovupd  8(%rsi,%r10,8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%r10,8)
    testq   %r10, %r10
    jne     .Ls2_vec
.Ls2_tail:
    movq    %r8, %r10
.Ls2_sca:
    cmpq    %r9, %r10
    jle     .Ls2_done
    decq    %r10
    movsd   -8(%rsi,%r10,8), %xmm0
    addsd    0(%rsi,%r10,8), %xmm0
    addsd    8(%rsi,%r10,8), %xmm0
    divsd   %xmm7, %xmm0
    movsd   %xmm0, (%rdi,%r10,8)
    jmp     .Ls2_sca
.Ls2_done:

    decq    %rax
    jne     .Ltime

    vzeroupper

.Ldone:
    ret

    .size   jacobi1d, .-jacobi1d
