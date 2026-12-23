/*
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * SysV AMD64 ABI:
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 */

    .text
    .globl heat3d
    .type heat3d,@function

heat3d:
    cmpq    $1, %rdi
    jl      .Ldone
    cmpq    $3, %rsi
    jl      .Ldone

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    /* Persistent across whole function:
       r12 = tsteps, r13 = n, r14 = A, r15 = B
       rbx = n*n
       rbp = step counter  (callee-saved, safe across calls)
    */
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15

    movq    %r13, %rbx
    imulq   %r13, %rbx             /* rbx = n*n */

    xorq    %rbp, %rbp             /* step counter */

.Lstep_loop:
    cmpq    %r12, %rbp
    jge     .Lepilogue

    movq    %r14, %rdi
    movq    %r15, %rsi
    movq    %r13, %rdx
    movq    %rbx, %rcx
    call    stencil_pass

    movq    %r15, %rdi
    movq    %r14, %rsi
    movq    %r13, %rdx
    movq    %rbx, %rcx
    call    stencil_pass

    incq    %rbp
    jmp     .Lstep_loop

.Lepilogue:
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
.Ldone:
    ret

/*
 * stencil_pass(src=rdi, dst=rsi, n=rdx, nn=rcx)
 * One stencil pass over interior points 1<=i,j,k<=n-2.
 * Fully saves/restores all callee-saved registers it uses.
 */
    .type stencil_pass,@function
stencil_pass:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Stable local registers for this whole routine:
       rbx = src
       rbp = dst
       r12 = n
       r13 = n-2 (max index inclusive)
       r14 = n*8        (j-stride in bytes)
       r15 = n*n*8      (i-stride in bytes)
    */
    movq    %rdi, %rbx
    movq    %rsi, %rbp
    movq    %rdx, %r12
    movq    %rdx, %r13
    subq    $2, %r13

    cmpq    $1, %r13
    jl      .Lsp_ret

    movq    %r12, %r14
    shlq    $3, %r14          /* n*8 */

    movq    %rcx, %r15
    shlq    $3, %r15          /* n*n*8 */

    movq    $1, %r8           /* i */

.Lsp_i_loop:
    cmpq    %r13, %r8
    jg      .Lsp_i_done

    movq    $1, %r9           /* j */

.Lsp_j_loop:
    cmpq    %r13, %r9
    jg      .Lsp_j_done

    /* row_off = (i*n + j)*n * 8 bytes */
    movq    %r8, %rax
    imulq   %r12, %rax        /* i*n */
    addq    %r9, %rax         /* i*n+j */
    imulq   %r12, %rax        /* (i*n+j)*n */
    shlq    $3, %rax          /* bytes */

    leaq    (%rbx,%rax), %rdx /* src row ptr (k=0) */
    leaq    (%rbp,%rax), %rcx /* dst row ptr (k=0) */

    movq    $1, %r10          /* k */

.Lsp_k_loop:
    cmpq    %r13, %r10
    jg      .Lsp_k_done

    /* center */
    vmovsd  (%rdx,%r10,8), %xmm0

    /* i-1 */
    movq    %rdx, %r11
    subq    %r15, %r11
    vmovsd  (%r11,%r10,8), %xmm1
    /* i+1 */
    movq    %rdx, %r11
    addq    %r15, %r11
    vaddsd  (%r11,%r10,8), %xmm1, %xmm1
    /* j-1 */
    movq    %rdx, %r11
    subq    %r14, %r11
    vaddsd  (%r11,%r10,8), %xmm1, %xmm1
    /* j+1 */
    movq    %rdx, %r11
    addq    %r14, %r11
    vaddsd  (%r11,%r10,8), %xmm1, %xmm1
    /* k-1 */
    leaq    -1(%r10), %rax
    vaddsd  (%rdx,%rax,8), %xmm1, %xmm1
    /* k+1 */
    leaq    1(%r10), %rax
    vaddsd  (%rdx,%rax,8), %xmm1, %xmm1

    /* lap = neighbor_sum - 6*center */
    vmovsd  .Lc6(%rip), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1

    vmovsd  .Lc0125(%rip), %xmm3
    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0

    vmovsd  %xmm0, (%rcx,%r10,8)

    incq    %r10
    jmp     .Lsp_k_loop
.Lsp_k_done:

    incq    %r9
    jmp     .Lsp_j_loop
.Lsp_j_done:

    incq    %r8
    jmp     .Lsp_i_loop
.Lsp_i_done:

.Lsp_ret:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .section .rodata
    .align 8
.Lc0125:
    .double 0.125
.Lc6:
    .double 6.0
