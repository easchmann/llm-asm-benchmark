/* bicg.S - AVX2 implementation of BICG kernel */
#include <stddef.h>

.text
.globl bicg
.type bicg, @function
bicg:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move arguments to saved registers */
    movq    %rdi, %r12        /* m */
    movq    %rsi, %r13        /* n */
    movq    %rdx, %r14        /* A */
    movq    %rcx, %r15        /* s */
    movq    %r8,  %rbx        /* q */
    movq    %r9,  %rbp        /* p */
    /* 7th argument r is on stack at 56(%rsp) after 6 pushes */
    movq    56(%rsp), %r10    /* r */

    /* Compute m8 = m * 8 (bytes per row) */
    movq    %r12, %r8
    shlq    $3, %r8

    /* Zero s array (size m) */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
    movq    %r12, %rcx
    shrq    $2, %rcx          /* rcx = m / 4 */
    testq   %rcx, %rcx
    jz      2f
1:  /* Vector zeroing loop (4 doubles per iteration) */
    vmovupd %ymm0, (%r15,%rax,8)
    addq    $4, %rax
    decq    %rcx
    jnz     1b
2:  /* Scalar remainder */
    movq    %r12, %rcx
    andq    $3, %rcx
    jz      3f
3:  vmovq   %xmm0, (%r15,%rax,8)
    addq    $1, %rax
    decq    %rcx
    jnz     3b

    /* Outer loop over rows i = 0..n-1 */
    xorq    %r11, %r11        /* i = 0 */
    movq    %r14, %rsi        /* current row pointer = A */
4:  cmpq    %r13, %r11
    jge     9f                /* exit outer loop */

    /* Load r[i] and broadcast to ymm1 */
    vmovsd  (%r10,%r11,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    /* Dot product accumulator */
    vxorpd  %ymm2, %ymm2, %ymm2

    /* Inner vector loop over j (step 4) */
    xorq    %rax, %rax
    movq    %r12, %rcx
    shrq    $2, %rcx
    testq   %rcx, %rcx
    jz      6f
5:  /* Load A[i][j:j+3] and p[j:j+3] */
    vmovupd (%rsi,%rax,8), %ymm3
    vmovupd (%rbp,%rax,8), %ymm4

    /* Accumulate q[i] += A * p */
    vmulpd  %ymm3, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    /* Update s[j:j+3] += r[i] * A[i][j:j+3] */
    vmulpd  %ymm1, %ymm3, %ymm5
    vaddpd  (%r15,%rax,8), %ymm5, %ymm5
    vmovupd %ymm5, (%r15,%rax,8)

    addq    $4, %rax
    decq    %rcx
    jnz     5b

    /* Horizontal sum of ymm2 -> xmm2 */
6:  vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

    /* Handle remainder elements (m % 4) */
    movq    %r12, %rcx
    andq    $3, %rcx
    jz      8f
    /* rax already points to first remainder element */
7:  vmovsd  (%rsi,%rax,8), %xmm3
    vmovsd  (%rbp,%rax,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    /* s update for remainder */
    vmulsd  %xmm1, %xmm3, %xmm5   /* xmm1 low 64 bits = r[i] */
    vaddsd  (%r15,%rax,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%r15,%rax,8)

    addq    $1, %rax
    decq    %rcx
    jnz     7b

    /* Store q[i] */
8:  vmovsd  %xmm2, (%rbx,%r11,8)

    /* Next row */
    addq    %r8, %rsi
    incq    %r11
    jmp     4b

9:  /* Restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size bicg, .-bicg
