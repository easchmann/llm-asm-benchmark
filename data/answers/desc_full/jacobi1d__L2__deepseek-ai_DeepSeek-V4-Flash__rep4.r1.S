    .text
    .globl jacobi1d
    .type jacobi1d, @function

// void jacobi1d(long tsteps, long n, double *A, double *B)
// rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movq    %rdi, %r15          // tsteps
    movq    %rsi, %r14          // n
    movq    %rdx, %r12          // A
    movq    %rcx, %r13          // B

    // n - 2 = interior count
    leaq    -2(%r14), %r11      // r11 = n-2
    // vector count = (n-2)/8
    movq    %r11, %rax
    shrq    $3, %rax            // rax = floor((n-2)/8)
    movq    %rax, %r10          // r10 = vector loop count (hi)
    // handle remainder
    leaq    -2(%r14), %rcx
    andq    $7, %rcx            // rcx = (n-2)%8

    // main tstep loop
    xorl    %ebx, %ebx          // tstep index
tloop:
    cmpq    %r15, %rbx
    jge     done

    // B_i = (A_{i-1}+A_i+A_{i+1})/3 for i=1..n-2
    // vector part
    xorl    %r8d, %r8d          // i = 0 (vector index)
    movq    %r10, %r9
    testq   %r9, %r9
    je      scalar_B

vec_B:
    // load A[i], A[i+1], A[i+2] ... 8 doubles at a time
    vmovupd (%r12,%r8,8), %ymm0     // A[i..i+7]
    vmovupd 8(%r12,%r8,8), %ymm1    // A[i+1..i+8]
    vmovupd 16(%r12,%r8,8), %ymm2   // A[i+2..i+9]

    vaddpd  %ymm0, %ymm1, %ymm0     // A[i]+A[i+1]
    vaddpd  %ymm0, %ymm2, %ymm0     // +A[i+2]
    vmulpd  .Lone_third(%rip), %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%r8,8)     // B[i] = ...

    addq    $8, %r8
    decq    %r9
    jnz     vec_B

    // scalar remainder
scalar_B:
    movq    %rcx, %r9
    testq   %r9, %r9
    je      A_step

    // i starts at n-2 - remainder
    movq    %r11, %rax
    subq    %r9, %rax               // start = (n-2)-rem
    leaq    1(%rax), %rsi           // first interior index = start+1

sB_loop:
    movsd   -8(%r12,%rsi,8), %xmm0  // A[i-1]
    addsd   (%r12,%rsi,8), %xmm0
    addsd   8(%r12,%rsi,8), %xmm0
    mulsd   .Lone_third(%rip), %xmm0
    movsd   %xmm0, (%r13,%rsi,8)
    incq    %rsi
    decq    %r9
    jnz     sB_loop

A_step:
    // A_i = (B_{i-1}+B_i+B_{i+1})/3
    xorl    %r8d, %r8d
    movq    %r10, %r9
    testq   %r9, %r9
    je      scalar_A

vec_A:
    vmovupd (%r13,%r8,8), %ymm0
    vmovupd 8(%r13,%r8,8), %ymm1
    vmovupd 16(%r13,%r8,8), %ymm2
    vaddpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm0
    vmulpd  .Lone_third(%rip), %ymm0, %ymm0
    vmovupd %ymm0, (%r12,%r8,8)
    addq    $8, %r8
    decq    %r9
    jnz     vec_A

scalar_A:
    movq    %rcx, %r9
    testq   %r9, %r9
    je      next_tstep
    movq    %r11, %rax
    subq    %r9, %rax
    leaq    1(%rax), %rsi

sA_loop:
    movsd   -8(%r13,%rsi,8), %xmm0
    addsd   (%r13,%rsi,8), %xmm0
    addsd   8(%r13,%rsi,8), %xmm0
    mulsd   .Lone_third(%rip), %xmm0
    movsd   %xmm0, (%r12,%rsi,8)
    incq    %rsi
    decq    %r9
    jnz     sA_loop

next_tstep:
    incq    %rbx
    jmp     tloop

done:
    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.Lone_third:
    .double 0.33333333333333333333
