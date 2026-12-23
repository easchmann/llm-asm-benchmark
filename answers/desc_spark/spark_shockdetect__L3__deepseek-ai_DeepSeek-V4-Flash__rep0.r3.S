    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function

# spark_shockdetect(long n, const double *q, double tiny, long *shock)
# rdi = n, rsi = q, xmm0 = tiny, rdx = shock
spark_shockdetect:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save tiny in xmm15
    movsd   %xmm0, %xmm15

    # Register usage:
    # rdi = n
    # rsi = q base
    # rdx = shock base
    # r8  = i (loop index)
    # r9  = offset for cell i-1
    # r10 = offset for cell i
    # r11 = offset for cell i+1
    # xmm15 = tiny
    # xmm0  = temporary

    xor     %r8, %r8
    # r9 = offset for i-1: (i)*56
    mov     %r8, %r9
    imul    $56, %r9, %r9
    # r10 = offset for i: (i+1)*56
    lea     56(%r9), %r10
    # r11 = offset for i+1: (i+2)*56
    lea     56(%r10), %r11

    jmp     .Lloop_start

.Lloop:
    # Load pressures
    movsd   (%rsi,%r9), %xmm1      # p_{i-1}
    movsd   (%rsi,%r10), %xmm2     # p_i
    movsd   (%rsi,%r11), %xmm3     # p_{i+1}

    # Compute absolute difference |p_{i+1} - p_{i-1}|
    movsd   %xmm3, %xmm0
    subsd   %xmm1, %xmm0
    andpd   .Labs_mask(%rip), %xmm0

    # Compute min of p_{i-1}, p_i, p_{i+1}
    movsd   %xmm1, %xmm4
    minsd   %xmm2, %xmm4
    minsd   %xmm3, %xmm4

    # Check first condition: abs_diff >= min_p
    comisd  %xmm4, %xmm0
    jb      .Lno_shock

    # Load velocities
    movsd   8(%rsi,%r9), %xmm4     # u_{i-1}
    movsd   8(%rsi,%r11), %xmm6    # u_{i+1}

    # Compute u_{i+1} - u_{i-1}
    movsd   %xmm6, %xmm5
    subsd   %xmm4, %xmm5

    # Compute sound speeds for cells i-1, i, i+1
    # Cell i-1:
    movsd   (%rsi,%r9), %xmm11     # p
    movsd   32(%rsi,%r9), %xmm12   # gamma
    mulsd   %xmm12, %xmm11         # gamma*p
    movsd   0(%rsi,%r9), %xmm10    # density
    comisd  %xmm15, %xmm10
    jb      .Luse_tiny_i_minus
    divsd   %xmm10, %xmm11
    jmp     .Lsqrt_i_minus
.Luse_tiny_i_minus:
    divsd   %xmm15, %xmm11
.Lsqrt_i_minus:
    sqrtsd  %xmm11, %xmm7

    # Cell i:
    movsd   (%rsi,%r10), %xmm11
    movsd   32(%rsi,%r10), %xmm12
    mulsd   %xmm12, %xmm11
    movsd   0(%rsi,%r10), %xmm10
    comisd  %xmm15, %xmm10
    jb      .Luse_tiny_i
    divsd   %xmm10, %xmm11
    jmp     .Lsqrt_i
.Luse_tiny_i:
    divsd   %xmm15, %xmm11
.Lsqrt_i:
    sqrtsd  %xmm11, %xmm8

    # Cell i+1:
    movsd   (%rsi,%r11), %xmm11
    movsd   32(%rsi,%r11), %xmm12
    mulsd   %xmm12, %xmm11
    movsd   0(%rsi,%r11), %xmm10
    comisd  %xmm15, %xmm10
    jb      .Luse_tiny_i_plus
    divsd   %xmm10, %xmm11
    jmp     .Lsqrt_i_plus
.Luse_tiny_i_plus:
    divsd   %xmm15, %xmm11
.Lsqrt_i_plus:
    sqrtsd  %xmm11, %xmm9

    # min of c_{i-1}, c_i, c_{i+1}
    movsd   %xmm7, %xmm14
    minsd   %xmm8, %xmm14
    minsd   %xmm9, %xmm14

    # compute -0.1 * min_c
    mulsd   .Lneg_point_one(%rip), %xmm14

    # Check second condition: u_diff <= -0.1 * min_c
    comisd  %xmm14, %xmm5
    jbe     .Lshock

.Lno_shock:
    movq    $0, (%rdx,%r8,8)
    jmp     .Lnext

.Lshock:
    movq    $1, (%rdx,%r8,8)

.Lnext:
    inc     %r8
    add     $56, %r9
    add     $56, %r10
    add     $56, %r11

.Lloop_start:
    cmp     %rdi, %r8
    jl      .Lloop

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.section .rodata
.align 16
.Labs_mask:
    .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
.align 8
.Lneg_point_one:
    .double -0.1

.size spark_shockdetect, .-spark_shockdetect
