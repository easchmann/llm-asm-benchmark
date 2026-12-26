/* Jacobi 1D stencil implementation using AVX2 */
/* void jacobi1d(long tsteps, long n, double *A, double *B) */

#include <immintrin.h>

.text
.globl jacobi1d
.type jacobi1d, @function
.align 16

jacobi1d:
    /* Prologue: save callee-saved registers we use */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* System V AMD64 calling convention:
     * rdi = tsteps
     * rsi = n
     * rdx = A
     * rcx = B
     */

    movq %rdi, %r15       /* tsteps */
    movq %rsi, %r14       /* n */
    movq %rdx, %r12       /* A */
    movq %rcx, %r13       /* B */

    /* Check if n < 3 (interior points = n-2 < 1) */
    cmpq $3, %r14
    jl  .Lreturn

    /* Precompute constants */
    vmovsd .LCONST_3(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0          /* ymm0 = 1.0/3.0 */

    /* Number of interior points = n - 2 */
    movq %r14, %rax
    subq $2, %rax
    movq %rax, %r11                   /* r11 = interior count */

    /* Align check for vectorization */
    /* We'll process 4 doubles per iteration (AVX2 256-bit) */
    testq $3, %r11                    /* Check if multiple of 4 */
    jz  .Lvector_loop_setup

    /* Scalar fallback for non-multiple of 4 or small n */
    jmp .Lscalar_outer

.Lvector_loop_setup:
    /* Vector loop: process 4 elements per iteration */
    movq %r15, %rbp                   /* tsteps counter */
    testq %rbp, %rbp
    jle .Lreturn

.Lvector_outer:
    /* First half-step: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 */
    /* Interior indices: 1 to n-2 inclusive */
    /* Vector indices: 0 to (n-3)/4 - 1 for 4-wide */
    xorq %rax, %rax                   /* vector index */
    movq %r11, %rbx
    shrq $2, %rbx                     /* rbx = vector count */

    testq %rbx, %rbx
    jz  .Lvector_first_remainder

.Lvector_first:
    /* Load A[i-1], A[i], A[i+1] for 4 elements */
    /* i = rax*4 + 1 */
    /* A[i-1] = A[rax*4] */
    /* A[i]   = A[rax*4 + 1] */
    /* A[i+1] = A[rax*4 + 2] */
    /* A[i+2] = A[rax*4 + 3] */
    /* A[i+3] = A[rax*4 + 4] */

    vmovupd (%r12,%rax,8), %ymm1          /* A[i-1..i+2] */
    vmovupd 32(%r12,%rax,8), %ymm2        /* A[i+1..i+4] */

    /* We need: for j=0..3: (A[i+j-1] + A[i+j] + A[i+j+1]) / 3 */
    /* ymm1 = [A[i-1], A[i], A[i+1], A[i+2]] */
    /* ymm2 = [A[i+1], A[i+2], A[i+3], A[i+4]] */
    /* Need A[i]..A[i+3] in middle */

    /* Extract middle: shuffle ymm1 to get A[i]..A[i+3] */
    vperm2f128 $0x21, %ymm1, %ymm2, %ymm3  /* ymm3 = [A[i+1], A[i+2], A[i+3], A[i+4]?] wait */

    /* Better approach: load three overlapping vectors */
    /* Load A[i-1..i+2], A[i..i+3], A[i+1..i+4] */
    vmovupd (%r12,%rax,8), %ymm1          /* A[i-1], A[i], A[i+1], A[i+2] */
    vmovupd 8(%r12,%rax,8), %ymm2         /* A[i], A[i+1], A[i+2], A[i+3] */
    vmovupd 16(%r12,%rax,8), %ymm3        /* A[i+1], A[i+2], A[i+3], A[i+4] */

    vaddpd %ymm2, %ymm1, %ymm1            /* A[i-1]+A[i], A[i]+A[i+1], ... */
    vaddpd %ymm3, %ymm1, %ymm1            /* sum of three */
    vmulpd %ymm0, %ymm1, %ymm1            /* divide by 3 */
    vmovupd %ymm1, (%r13,%rax,8)          /* store to B[i..i+3] */

    addq $4, %rax
    decq %rbx
    jnz .Lvector_first

.Lvector_first_remainder:
    /* Handle remainder elements (0-3) with scalar */
    movq %r11, %rbx
    andq $3, %rbx
    testq %rbx, %rbx
    jz  .Lvector_second

    leaq (%r12,%rax,8), %r8       /* A + i */
    leaq (%r13,%rax,8), %r9       /* B + i */
    movq $1, %rcx                 /* interior index offset = 1 */
    addq %rax, %rcx               /* actual index = rax*4 + 1 */

.Lvector_first_scalar:
    vmovsd -8(%r8), %xmm1         /* A[i-1] */
    vmovsd (%r8), %xmm2           /* A[i] */
    vmovsd 8(%r8), %xmm3          /* A[i+1] */
    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm3, %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r9)

    addq $8, %r8
    addq $8, %r9
    decq %rbx
    jnz .Lvector_first_scalar

.Lvector_second:
    /* Second half-step: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 */
    xorq %rax, %rax
    movq %r11, %rbx
    shrq $2, %rbx

    testq %rbx, %rbx
    jz  .Lvector_second_remainder

.Lvector_second_loop:
    vmovupd (%r13,%rax,8), %ymm1          /* B[i-1..i+2] */
    vmovupd 8(%r13,%rax,8), %ymm2         /* B[i..i+3] */
    vmovupd 16(%r13,%rax,8), %ymm3        /* B[i+1..i+4] */

    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r12,%rax,8)          /* store to A[i..i+3] */

    addq $4, %rax
    decq %rbx
    jnz .Lvector_second_loop

.Lvector_second_remainder:
    movq %r11, %rbx
    andq $3, %rbx
    testq %rbx, %rbx
    jz  .Lvector_step_done

    leaq (%r13,%rax,8), %r8       /* B + i */
    leaq (%r12,%rax,8), %r9       /* A + i */

.Lvector_second_scalar:
    vmovsd -8(%r8), %xmm1         /* B[i-1] */
    vmovsd (%r8), %xmm2           /* B[i] */
    vmovsd 8(%r8), %xmm3          /* B[i+1] */
    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm3, %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r9)

    addq $8, %r8
    addq $8, %r9
    decq %rbx
    jnz .Lvector_second_scalar

.Lvector_step_done:
    decq %rbp
    jnz .Lvector_outer
    jmp .Lreturn

/* Scalar implementation for non-vectorizable cases */
.Lscalar_outer:
    movq %r15, %rbp                   /* tsteps */
    testq %rbp, %rbp
    jle .Lreturn

.Lscalar_step:
    /* B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i = 1 to n-2 */
    movq $1, %rax                     /* i = 1 */
    movq %r14, %rbx
    subq $1, %rbx                     /* n-1 */

.Lscalar_first:
    vmovsd -8(%r12,%rax,8), %xmm1     /* A[i-1] */
    vmovsd (%r12,%rax,8), %xmm2       /* A[i] */
    vmovsd 8(%r12,%rax,8), %xmm3      /* A[i+1] */
    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm3, %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r13,%rax,8)       /* B[i] */

    incq %rax
    cmpq %rbx, %rax
    jne .Lscalar_first

    /* A[i] = (B[i-1] + B[i] + B[i+1]) / 3 */
    movq $1, %rax

.Lscalar_second:
    vmovsd -8(%r13,%rax,8), %xmm1     /* B[i-1] */
    vmovsd (%r13,%rax,8), %xmm2       /* B[i] */
    vmovsd 8(%r13,%rax,8), %xmm3      /* B[i+1] */
    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm3, %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r12,%rax,8)       /* A[i] */

    incq %rax
    cmpq %rbx, %rax
    jne .Lscalar_second

    decq %rbp
    jnz .Lscalar_step

.Lreturn:
    /* Epilogue */
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.section .rodata
.align 32
LCONST_3:
    .long 0x3fd55555    /* 1.0/3.0 as double */
    .long 0x3fd55555
    .long 0x3fd55555
    .long 0x3fd55555

.size jacobi1d, .-jacobi1d
