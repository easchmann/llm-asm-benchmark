    .text
    .globl mm3
    .type mm3, @function

    /*
     * Common matrix-multiplication stage.
     *
     * On entry:
     *   RDI = number of output rows
     *   RSI = reduction length
     *   RDX = output row length
     *   RCX = output row length rounded down to a multiple of 4
     *   R8  = Q/output row stride in bytes
     *   R9  = P row stride in bytes
     *   R13 = P base
     *   R15 = Q base
     *   R12 = output base
     */
    .macro MM_STAGE
0:
    movq %r15, %r14
    vbroadcastsd (%r13), %ymm0
    xorl %r11d, %r11d

    /* Initialize this output row with reduction element zero. */
1:
    cmpq %rcx, %r11
    jge 2f
    vmovupd (%r14,%r11,8), %ymm1
    vmulpd %ymm1, %ymm0, %ymm2
    vmovupd %ymm2, (%r12,%r11,8)
    addq $4, %r11
    jmp 1b

2:
    cmpq %rdx, %r11
    jge 3f
    vmovsd (%r14,%r11,8), %xmm1
    vmulsd %xmm1, %xmm0, %xmm2
    vmovsd %xmm2, (%r12,%r11,8)
    incq %r11
    jmp 2b

    /* Accumulate reduction elements one through R-1. */
3:
    movq $1, %r10
4:
    cmpq %rsi, %r10
    jge 8f
    vbroadcastsd (%r13,%r10,8), %ymm0
    addq %r8, %r14
    xorl %r11d, %r11d

5:
    cmpq %rcx, %r11
    jge 6f
    vmovupd (%r14,%r11,8), %ymm1
    vmulpd %ymm1, %ymm0, %ymm2
    vmovupd (%r12,%r11,8), %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r12,%r11,8)
    addq $4, %r11
    jmp 5b

6:
    cmpq %rdx, %r11
    jge 7f
    vmovsd (%r14,%r11,8), %xmm1
    vmulsd %xmm1, %xmm0, %xmm2
    vmovsd (%r12,%r11,8), %xmm3
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%r12,%r11,8)
    incq %r11
    jmp 6b

7:
    incq %r10
    jmp 4b

8:
    incq %rbx
    addq %r9, %r13
    addq %r8, %r12
    cmpq %rdi, %rbx
    jl 0b
    .endm

mm3:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $64, %rsp

    /* Preserve dimensions and E in the fixed local area. */
    movq %rdi, -48(%rbp)       /* ni */
    movq %rsi, -56(%rbp)       /* nj */
    movq %rdx, -64(%rbp)       /* nk */
    movq %rcx, -72(%rbp)       /* nl */
    movq %r8,  -80(%rbp)       /* nm */
    movq %r9,  -88(%rbp)       /* E */

    /* E = A * B: N = ni, R = nk, W = nj. */
    movq -48(%rbp), %rdi
    movq -64(%rbp), %rsi
    movq -56(%rbp), %rdx
    movq %rdx, %rcx
    andq $-4, %rcx
    leaq 0(,%rdx,8), %r8
    leaq 0(,%rsi,8), %r9
    movq 16(%rbp), %r13        /* A */
    movq 24(%rbp), %r15        /* B */
    movq -88(%rbp), %r12       /* E */
    xorl %ebx, %ebx
    MM_STAGE

    /* F = C * D: N = nj, R = nm, W = nl. */
    movq -56(%rbp), %rdi
    movq -80(%rbp), %rsi
    movq -72(%rbp), %rdx
    movq %rdx, %rcx
    andq $-4, %rcx
    leaq 0(,%rdx,8), %r8
    leaq 0(,%rsi,8), %r9
    movq 40(%rbp), %r13        /* C */
    movq 48(%rbp), %r15        /* D */
    movq 32(%rbp), %r12        /* F */
    xorl %ebx, %ebx
    MM_STAGE

    /* G = E * F: N = ni, R = nj, W = nl. */
    movq -48(%rbp), %rdi
    movq -56(%rbp), %rsi
    movq -72(%rbp), %rdx
    movq %rdx, %rcx
    andq $-4, %rcx
    leaq 0(,%rdx,8), %r8
    leaq 0(,%rsi,8), %r9
    movq -88(%rbp), %r13       /* E */
    movq 32(%rbp), %r15        /* F */
    movq 56(%rbp), %r12        /* G */
    xorl %ebx, %ebx
    MM_STAGE

    vzeroupper
    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
