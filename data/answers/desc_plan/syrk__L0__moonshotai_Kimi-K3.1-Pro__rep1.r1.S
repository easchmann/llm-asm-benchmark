    .text
    .globl syrk
    .type syrk, @function
syrk:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14              # n
    movq    %rsi, %r15              # m
    movq    %rdx, %r12              # original C base
    movq    %rcx, %r13              # original A base
    leaq    (,%rsi,8), %rbp         # A row stride = 8*m
    leaq    (,%rdi,8), %rdi         # C row stride = 8*n
    xorl    %ebx, %ebx              # i = 0

    vbroadcastsd %xmm1, %ymm1       # beta in all four lanes

    # Construct the 64-bit gather indices [0, m, 2*m, 3*m].
    # Build the low and high 128-bit halves separately, since each
    # 128-bit vpinsrq destination has only two qword lanes.
    vpxor   %ymm2, %ymm2, %ymm2
    vpinsrq $1, %r15, %xmm2, %xmm2  # low half = [0, m]

    vpxor   %ymm3, %ymm3, %ymm3
    leaq    (%r15,%r15), %rax       # 2*m
    vpinsrq $0, %rax, %xmm3, %xmm3
    leaq    (%rax,%r15), %rax       # 3*m
    vpinsrq $1, %rax, %xmm3, %xmm3  # high half = [2*m, 3*m]
    vinserti128 $1, %xmm3, %ymm2, %ymm2

.Lrow_loop:
    leaq    1(%rbx), %r8            # L = i + 1
    movq    %r8, %rsi
    andq    $-4, %rsi               # V = L rounded down to a multiple of 4

    # Scale C[i,0..i] by beta.
    xorl    %r9d, %r9d              # j = 0
.Lscale_vector_loop:
    cmpq    %rsi, %r9
    jge     .Lscale_scalar_begin
    vmovupd (%rdx,%r9,8), %ymm6
    vmulpd  %ymm1, %ymm6, %ymm6
    vmovupd %ymm6, (%rdx,%r9,8)
    addq    $4, %r9
    jmp     .Lscale_vector_loop

.Lscale_scalar_begin:
    cmpq    %r8, %r9
    jge     .Lscale_done
    vmovsd  (%rdx,%r9,8), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vmovsd  %xmm6, (%rdx,%r9,8)
    incq    %r9
    jmp     .Lscale_scalar_begin

.Lscale_done:
    xorl    %r10d, %r10d            # k = 0

.Lk_loop:
    cmpq    %r15, %r10
    jge     .Lrow_done

    # t = alpha * A[i,k], then broadcast t.
    vmovsd  (%rcx,%r10,8), %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    vbroadcastsd %xmm4, %ymm4

    leaq    (%r13,%r10,8), %r11     # &A[0,k]
    xorl    %r9d, %r9d              # j = 0

.Lupdate_vector_loop:
    cmpq    %rsi, %r9
    jge     .Lupdate_scalar_begin

    vpcmpeqd %ymm3, %ymm3, %ymm3    # gather consumes its mask
    vgatherqpd %ymm3, (%r11,%ymm2,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vmovupd (%rdx,%r9,8), %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%rdx,%r9,8)

    addq    $4, %r9
    leaq    (%r11,%rbp,4), %r11     # advance four A rows
    jmp     .Lupdate_vector_loop

.Lupdate_scalar_begin:
    cmpq    %r8, %r9
    jge     .Lk_done

    vmovsd  (%r11), %xmm5           # A[j,k]
    vmulsd  %xmm4, %xmm5, %xmm5
    vmovsd  (%rdx,%r9,8), %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%rdx,%r9,8)

    incq    %r9
    addq    %rbp, %r11              # advance one A row
    jmp     .Lupdate_scalar_begin

.Lk_done:
    incq    %r10
    jmp     .Lk_loop

.Lrow_done:
    incq    %rbx
    addq    %rdi, %rdx              # next C row
    addq    %rbp, %rcx              # next A row
    cmpq    %r14, %rbx
    jl      .Lrow_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
