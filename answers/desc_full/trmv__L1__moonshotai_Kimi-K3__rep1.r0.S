/* call-id: 939714 */
/* void trmv(long n, const double *L, const double *x, double *y)
 *   rdi = n, rsi = L, rdx = x, rcx = y
 * y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]
 */
    .text
    .globl  trmv
    .type   trmv, @function

trmv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    xorl    %ebx, %ebx            # i = 0
    movq    %rsi, %r12            # r12 = pointer to current row of L
    leaq    0(,%rdi,8), %r13      # r13 = row stride in bytes (8*n)

.Lrow_loop:                       # n >= 1, so enter the loop directly
    leaq    1(%rbx), %r11         # r11 = m = i+1 (dot product length)
    movq    %r11, %r10
    andq    $-4, %r10             # end index for one 4-wide block
    movq    %r11, %rsi
    andq    $-8, %rsi             # end index for the 8-wide main loop

    vxorpd  %ymm0, %ymm0, %ymm0   # vector accumulator 0
    vxorpd  %ymm1, %ymm1, %ymm1   # vector accumulator 1
    xorl    %eax, %eax            # j = 0

.Lloop8:                          # 8 elements per iteration
    cmpq    %rsi, %rax
    jge     .Lloop8_done
    vmovupd 0(%r12,%rax,8), %ymm2
    vmulpd  0(%rdx,%rax,8), %ymm2, %ymm2
    vmovupd 32(%r12,%rax,8), %ymm3
    vmulpd  32(%rdx,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $8, %rax
    jmp     .Lloop8
.Lloop8_done:

    cmpq    %r10, %rax            # one 4-wide block if m % 8 >= 4
    jge     .Lloop4_done
    vmovupd 0(%r12,%rax,8), %ymm2
    vmulpd  0(%rdx,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %rax
.Lloop4_done:

    vaddpd  %ymm1, %ymm0, %ymm0   # merge the two accumulators
    vextractf128 $1, %ymm0, %xmm1 # horizontal sum of the 4 lanes
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lscalar_loop:                    # remaining m % 4 elements
    cmpq    %r11, %rax
    jge     .Lscalar_done
    vmovsd  0(%r12,%rax,8), %xmm1
    vmulsd  0(%rdx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Lscalar_loop
.Lscalar_done:

    vmovsd  %xmm0, 0(%rcx,%rbx,8) # y[i] = result

    addq    %r13, %r12            # advance to the next row of L
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .Lrow_loop

    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
