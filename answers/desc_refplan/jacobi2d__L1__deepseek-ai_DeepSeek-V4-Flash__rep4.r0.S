/* jacobi2d.S - x86-64 AT&T syntax */
    .text

.globl jacobi2d
.type jacobi2d, @function

    .section .rodata
    .align 32
.Ldouble_0p2:
    .double 0.2, 0.2, 0.2, 0.2

.text

jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14          /* extra callee-saved for temp */

    /* Load 0.2 into ymm15 */
    vbroadcastsd .Ldouble_0p2(%rip), %ymm15

    /* Compute 2*tsteps in rdi */
    shlq    $1, %rdi

    /* n in rsi, A in rdx, B in rcx */
    /* Precompute 8*n -> r13 */
    movq    %rsi, %r13
    shlq    $3, %r13

    /* Vector end: 1 + ((n-2) & -4) -> rax */
    movq    %rsi, %rax
    subq    $2, %rax
    andq    $-4, %rax
    incq    %rax

.Lhalfstep_loop:
    /* Set up row i=1 pointers */
    movq    %rdx, %r10          /* src row i */
    addq    %r13, %r10
    movq    %rcx, %r11          /* dst row i */
    addq    %r13, %r11
    movq    %rdx, %rbx          /* src row i-1 */
    movq    %rdx, %r12
    addq    %r13, %r12
    addq    %r13, %r12          /* src row i+1 */

    movq    $1, %r8             /* i */

.Lrow_loop:
    /* Check if i < n-1 */
    movq    %rsi, %r14
    subq    $1, %r14
    cmp %r8, %r14
    jle .Lrow_done

    /* Vector part */
    movq    $1, %r9
.Lvec_loop:
    cmp %rax, %r9
    jge .Lscalar_setup

    vmovupd (%r10,%r9,8), %ymm0
    vmovupd -8(%r10,%r9,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%r10,%r9,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r12,%r9,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rbx,%r9,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r9,8)

    addq    $4, %r9
    jmp .Lvec_loop

.Lscalar_setup:
    /* Scalar loop: j from rax to n-2 */
    movq    %rsi, %r14
    subq    $1, %r14
.Lscalar_loop:
    cmp %r14, %r9
    jge .Lscalar_done

    movsd   (%r10,%r9,8), %xmm0
    addsd   -8(%r10,%r9,8), %xmm0
    addsd   8(%r10,%r9,8), %xmm0
    addsd   (%r12,%r9,8), %xmm0
    addsd   (%rbx,%r9,8), %xmm0
    mulsd   .Ldouble_0p2(%rip), %xmm0
    movsd   %xmm0, (%r11,%r9,8)

    incq    %r9
    jmp .Lscalar_loop

.Lscalar_done:
    /* Advance row pointers */
    addq    %r13, %r10
    addq    %r13, %r11
    addq    %r13, %rbx
    addq    %r13, %r12
    incq    %r8
    jmp .Lrow_loop

.Lrow_done:
    /* Swap rdx and rcx */
    movq    %rdx, %r14
    movq    %rcx, %rdx
    movq    %r14, %rcx

    decq    %rdi
    jnz .Lhalfstep_loop

    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

.size jacobi2d, .-jacobi2d
