/*
 * 3D Heat Equation Solver (scalar implementation)
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64 ABI calling convention:
 *   tsteps in RDI, n in RSI, A in RDX, B in RCX
 */
.section .text
.globl heat3d
.align 16
heat3d:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move arguments to callee-saved registers for preservation */
    movq    %rsi, %r12            # n
    movq    %rdi, %r13            # tsteps
    movq    %rdx, %r14            # A (src)
    movq    %rcx, %r15            # B (dst)

    /* Precompute strides:
     * stride_i = n * n * 8
     * stride_j = n * 8
     */
    movq    %r12, %rax
    imulq   %r12, %rax            # n*n
    shlq    $3, %rax              # *8
    movq    %rax, %rbx            # stride_i in rbx

    movq    %r12, %rbp
    shlq    $3, %rbp              # stride_j in rbp (n*8)

    /* Load constants 0.125 and 0.25 into xmm registers */
    movsd   c_0p125(%rip), %xmm14
    movsd   c_0p25(%rip),  %xmm15

    /* base_i = i * stride_i, start with i=1 */
    movq    %rbx, %r8             # base_i = stride_i
    movq    $1, %r9               # i_counter = 1

.L_tsteps_loop:
    /* i loop: 1 <= i <= n-2 */
.L_i_loop:
    /* j loop: 1 <= j <= n-2 */
    movq    $1, %r10              # j_counter = 1
.L_j_loop:
    /* Compute pointers for current (i,j):
     * center_ptr = src + base_i + j * stride_j
     * north_ptr  = center_ptr - stride_i
     * south_ptr  = center_ptr + stride_i
     * dst_ptr    = dst + base_i + j * stride_j
     */
    movq    %r10, %rax
    imulq   %rbp, %rax            # rax = j * stride_j

    leaq    (%r14, %r8), %rdi     # rdi = src + base_i
    addq    %rax, %rdi            # center_ptr

    leaq    (%rdi, %rbx, -1), %rsi # north_ptr = center_ptr - stride_i
    leaq    (%rdi, %rbx, 1), %rdx  # south_ptr = center_ptr + stride_i

    leaq    (%r15, %r8), %rcx     # rcx = dst + base_i
    addq    %rax, %rcx            # dst_ptr

    /* k loop: 1 <= k <= n-2 */
    movq    $1, %r11              # k_counter = 1
.L_k_loop:
    /* Load the seven values needed for the stencil */
    vmovsd  (%rdi, %r11, 8), %xmm0       # center   (k)
    vmovsd  (%rsi, %r11, 8), %xmm1       # north    (i-1)
    vmovsd  (%rdx, %r11, 8), %xmm2       # south    (i+1)

    /* west (j-1) and east (j+1) */
    leaq    (%rdi, %rbp, -1), %rax       # west_ptr = center_ptr - stride_j
    vmovsd  (%rax, %r11, 8), %xmm3       # west
    leaq    (%rdi, %rbp, 1), %rax        # east_ptr = center_ptr + stride_j
    vmovsd  (%rax, %r11, 8), %xmm4       # east

    /* left (k-1) and right (k+1) */
    vmovsd  -8(%rdi, %r11, 8), %xmm5     # left
    vmovsd  8(%rdi, %r11, 8), %xmm6      # right

    /* sum = north + south + west + east + left + right */
    vaddsd  %xmm1, %xmm2, %xmm7
    vaddsd  %xmm3, %xmm4, %xmm8
    vaddsd  %xmm5, %xmm6, %xmm9
    vaddsd  %xmm7, %xmm8, %xmm7
    vaddsd  %xmm7, %xmm9, %xmm7          # sum in xmm7

    /* result = 0.25 * center + 0.125 * sum */
    vmulsd  %xmm15, %xmm0, %xmm0         # 0.25 * center
    vmulsd  %xmm14, %xmm7, %xmm7         # 0.125 * sum
    vaddsd  %xmm7, %xmm0, %xmm0          # result in xmm0

    /* Store result */
    vmovsd  %xmm0, (%rcx, %r11, 8)

    /* Increment k and loop */
    incq    %r11
    movq    %r12, %rax
    subq    $2, %rax                    # n-2
    cmpq    %rax, %r11
    jle     .L_k_loop

    /* Next j */
    incq    %r10
    movq    %r12, %rax
    subq    $2, %rax                    # n-2
    cmpq    %rax, %r10
    jle     .L_j_loop

    /* Next i: increment base_i by stride_i */
    addq    %rbx, %r8
    incq    %r9
    movq    %r12, %rax
    subq    $2, %rax                    # n-2
    cmpq    %rax, %r9
    jle     .L_i_loop

    /* Swap src and dst for next time step */
    movq    %r14, %rax
    movq    %r15, %r14
    movq    %rax, %r15

    /* Decrement tsteps and loop */
    decq    %r13
    jnz     .L_tsteps_loop

    /* Restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.section .rodata
.align 8
c_0p125:
    .double 0.125
c_0p25:
    .double 0.25
