/*
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64 ABI:  tsteps = %rdi,  n = %rsi,  A = %rdx,  B = %rcx
 *
 * One Jacobi step:
 *   for i = 1 .. n-2:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3
 *   for i = 1 .. n-2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3
 * Element 0 and element n-1 of both arrays are never written.
 *
 * The two half steps have exactly the same code, with the roles of A and
 * B exchanged, so the inner kernel is written once and is re-entered with
 * the source/destination pointers swapped.
 *
 * AVX2 is used: 4 doubles per vector.  The addition order
 * ((A[i-1] + A[i]) + A[i+1]) followed by a real division by 3.0 reproduces
 * the IEEE-754 result of the corresponding C code exactly.
 *
 * All loads/stores are unaligned (vmovupd / vmovsd), no assumptions about
 * alignment or on the runtime values of n / tsteps.
 */

    .text
    .p2align 4
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rsi, %rbx          /* rbx = n                              */
    movq    %rdx, %r12          /* r12 = A                              */
    movq    %rcx, %r13          /* r13 = B                              */
    movq    %rdi, %r14          /* r14 = tsteps                         */

    testq   %r14, %r14
    je      .Ldone

    vbroadcastsd .LC3(%rip), %ymm7   /* ymm7 = [3.0, 3.0, 3.0, 3.0]     */

.Ltstep:
    movq    %r12, %r15          /* source base  (first half: A)         */
    movq    %r13, %rbp          /* dest   base  (first half: B)         */

    .p2align 4
.Lhalf:
    movq    %rbx, %rdi
    subq    $2, %rdi            /* rdi = count = n-2                    */
    movq    %rdi, %rsi
    andq    $3, %rsi            /* rsi = tail = count & 3               */
    shrq    $2, %rdi            /* rdi = vec  = count >> 2              */

    leaq    0(%r15), %r8        /* &src[i-1]  (i starts at 1)           */
    leaq    8(%r15), %r9        /* &src[i]                              */
    leaq    16(%r15), %r10      /* &src[i+1]                            */
    leaq    8(%rbp), %r11       /* &dst[i]                              */

    testq   %rdi, %rdi
    jz      2f

    .p2align 4
1:                              /* 4 interior points per iteration      */
    vmovupd (%r8),  %ymm0       /* src[i-1 .. i+2]                      */
    vmovupd (%r9),  %ymm1       /* src[i   .. i+3]                      */
    vmovupd (%r10), %ymm2       /* src[i+1 .. i+4]                      */
    vaddpd  %ymm1, %ymm0, %ymm0 /* (one) + (two)                        */
    vaddpd  %ymm2, %ymm0, %ymm0 /* ((one+two) + three)                  */
    vdivpd  %ymm7, %ymm0, %ymm0 /* / 3.0                                */
    vmovupd %ymm0, (%r11)
    addq    $32, %r8
    addq    $32, %r9
    addq    $32, %r10
    addq    $32, %r11
    subq    $1, %rdi
    jnz     1b

2:  testq   %rsi, %rsi
    jz      4f

    .p2align 4
3:                              /* at most 3 remaining points           */
    vmovsd  (%r8),  %xmm0
    vaddsd  (%r9),  %xmm0, %xmm0
    vaddsd  (%r10), %xmm0, %xmm0
    vdivsd  %xmm7,  %xmm0, %xmm0
    vmovsd  %xmm0, (%r11)
    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %r10
    addq    $8, %r11
    subq    $1, %rsi
    jnz     3b

4:  xchgq   %r15, %rbp          /* exchange source and destination      */
    cmpq    %r12, %r15
    jne     .Lhalf              /* 2nd half: A[i] = (B[i-1]+B[i]+B[i+1])/3 */
    subq    $1, %r14
    jnz     .Ltstep

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .p2align 3
.LC3:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
