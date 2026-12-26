/* jacobi1d.S - Jacobi 1D stencil computation */
.globl jacobi1d
.type jacobi1d, @function

.text

/* Function: jacobi1d(long tsteps, long n, double *A, double *B) */
/* rdi = tsteps, rsi = n, rdx = A, rcx = B */

jacobi1d:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Save arguments in callee-saved registers */
    movq  %rdi, %r14        /* tsteps */
    movq  %rsi, %r15        /* n */
    movq  %rdx, %r8         /* A */
    movq  %rcx, %r9         /* B */

    leaq  -2(%r15), %r10    /* n-2 = interior count */

    /* Scalar fallback for small n or edge cases */
    cmpq  $3, %r15
    jle   .Lscalar_only

    /* Try AVX2 path first */
    /* Check CPUID max leaf */
    movl  $0, %eax
    cpuid
    cmpl  $7, %eax
    jb    .Ltry_sse2

    /* Check AVX2 bit (bit 5 of EBX after CPUID.7.0) */
    movl  $7, %eax
    xorl  %ecx, %ecx
    cpuid
    testl $0x20, %ebx
    jz    .Ltry_sse2

    /* AVX2 path: process 4 doubles at a time */
    movq  %r10, %rax
    shrq  $2, %rax
    jz    .Ltry_sse2       /* fewer than 4 interior points */

    /* Main AVX2 loop over tsteps */
.Lavx2_tsteps:
    movq  %r14, %r11
1:
    /* Update B from A */
    xorl  %ecx, %ecx
    movq  %r8, %rdx
    movq  %r9, %rsi
2:
    vmovupd -8(%rdx), %ymm0
    vmovupd  0(%rdx), %ymm1
    vmovupd  8(%rdx), %ymm2
    
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  .Lone_third_avx(%rip), %ymm3, %ymm3
    
    vmovupd %ymm3, 0(%rsi)
    
    addq  $32, %rdx
    addq  $32, %rsi
    addq  $4, %rcx
    cmpq  %r10, %rcx
    jl    2b

    /* Handle remainder for AVX2 (1-3 remaining elements) */
    movq  %r10, %rax
    andq  $3, %rax
    jz    4f

    movq  %r10, %rcx
    subq  %rax, %rcx        /* rcx = index where remainder starts */
    leaq  (%r8,%rcx,8), %rdx
    leaq  (%r9,%rcx,8), %rsi

    /* Update B remainder */
5:
    movsd  -8(%rdx), %xmm0
    addsd   0(%rdx), %xmm0
    addsd   8(%rdx), %xmm0
    divsd   .Lthree(%rip), %xmm0
    movsd   %xmm0, 0(%rsi)
    
    incq   %rcx
    addq   $8, %rdx
    addq   $8, %rsi
    cmpq   %r10, %rcx
    jl     5b

    /* Update A from B */
    xorl  %ecx, %ecx
    movq  %r9, %rdx
    movq  %r8, %rsi
3:
    vmovupd -8(%rdx), %ymm0
    vmovupd  0(%rdx), %ymm1
    vmovupd  8(%rdx), %ymm2
    
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  .Lone_third_avx(%rip), %ymm3, %ymm3
    
    vmovupd %ymm3, 0(%rsi)
    
    addq  $32, %rdx
    addq  $32, %rsi
    addq  $4, %rcx
    cmpq  %r10, %rcx
    jl    3b

    /* Handle remainder for AVX2 (1-3 remaining elements) */
    movq  %r10, %rax
    andq  $3, %rax
    jz    4f

    movq  %r10, %rcx
    subq  %rax, %rcx        /* rcx = index where remainder starts */
    leaq  (%r9,%rcx,8), %rdx
    leaq  (%r8,%rcx,8), %rsi

    /* Update A remainder */
6:
    movsd  -8(%rdx), %xmm0
    addsd   0(%rdx), %xmm0
    addsd   8(%rdx), %xmm0
    divsd   .Lthree(%rip), %xmm0
    movsd   %xmm0, 0(%rsi)
    
    incq   %rcx
    addq   $8, %rdx
    addq   $8, %rsi
    cmpq   %r10, %rcx
    jl     6b

4:
    decq   %r11
    jnz    1b
    jmp    .Ldone

.Ltry_sse2:
    /* SSE2 path: process 2 doubles at a time */
    movq  %r10, %rax
    shrq  $1, %rax
    jz    .Lscalar_only

    movq  %r14, %r11
7:
    /* Update B from A */
    xorl  %ecx, %ecx
    movq  %r8, %rdx
    movq  %r9, %rsi
8:
    movupd -8(%rdx), %xmm0
    movupd  0(%rdx), %xmm1
    movupd  8(%rdx), %xmm2
    
    addpd  %xmm0, %xmm1
    addpd  %xmm2, %xmm1
    mulpd  .Lone_third_sse(%rip), %xmm1
    
    movupd %xmm1, 0(%rsi)
    
    addq  $16, %rdx
    addq  $16, %rsi
    addq  $2, %rcx
    cmpq  %r10, %rcx
    jl    8b

    /* Handle remainder (1 element) */
    movq  %r10, %rax
    andq  $1, %rax
    jz    10f

    movq  %r10, %rcx
    decq  %rcx
    leaq  (%r8,%rcx,8), %rdx
    leaq  (%r9,%rcx,8), %rsi
    
    movsd -8(%rdx), %xmm0
    addsd  0(%rdx), %xmm0
    addsd  8(%rdx), %xmm0
    divsd .Lthree(%rip), %xmm0
    movsd %xmm0, 0(%rsi)

10:
    /* Update A from B */
    xorl  %ecx, %ecx
    movq  %r9, %rdx
    movq  %r8, %rsi
9:
    movupd -8(%rdx), %xmm0
    movupd  0(%rdx), %xmm1
    movupd  8(%rdx), %xmm2
    
    addpd  %xmm0, %xmm1
    addpd  %xmm2, %xmm1
    mulpd  .Lone_third_sse(%rip), %xmm1
    
    movupd %xmm1, 0(%rsi)
    
    addq  $16, %rdx
    addq  $16, %rsi
    addq  $2, %rcx
    cmpq  %r10, %rcx
    jl    9b

    /* Handle remainder (1 element) */
    movq  %r10, %rax
    andq  $1, %rax
    jz    11f

    movq  %r10, %rcx
    decq  %rcx
    leaq  (%r9,%rcx,8), %rdx
    leaq  (%r8,%rcx,8), %rsi
    
    movsd -8(%rdx), %xmm0
    addsd  0(%rdx), %xmm0
    addsd  8(%rdx), %xmm0
    divsd .Lthree(%rip), %xmm0
    movsd %xmm0, 0(%rsi)

11:
    decq  %r11
    jnz   7b
    jmp   .Ldone

.Lscalar_only:
    /* Scalar implementation for any n >= 3 */
    movq  %r15, %r10
    subq  $2, %r10     /* n-2 */
    movq  %r14, %r11
12:
    /* Update B */
    movq  $1, %rcx
13:
    movq  %rcx, %rax
    imulq $8, %rax, %rax
    movsd -8(%r8,%rax), %xmm0
    addsd  0(%r8,%rax), %xmm0
    addsd  8(%r8,%rax), %xmm0
    divsd .Lthree(%rip), %xmm0
    movsd %xmm0, 0(%r9,%rax)
    incq  %rcx
    cmpq  %r10, %rcx
    jle   13b

    /* Update A */
    movq  $1, %rcx
14:
    movq  %rcx, %rax
    imulq $8, %rax, %rax
    movsd -8(%r9,%rax), %xmm0
    addsd  0(%r9,%rax), %xmm0
    addsd  8(%r9,%rax), %xmm0
    divsd .Lthree(%rip), %xmm0
    movsd %xmm0, 0(%r8,%rax)
    incq  %rcx
    cmpq  %r10, %rcx
    jle   14b

    decq  %r11
    jnz   12b

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 32
.Lone_third_avx:
    .double 0.33333333333333333333
    .double 0.33333333333333333333
    .double 0.33333333333333333333
    .double 0.33333333333333333333
.align 16
.Lone_third_sse:
    .double 0.33333333333333333333
    .double 0.33333333333333333333
.align 8
.Lthree:
    .double 3.0

.size jacobi1d, .-jacobi1d
