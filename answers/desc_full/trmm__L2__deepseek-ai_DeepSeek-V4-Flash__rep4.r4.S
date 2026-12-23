.text
.globl trmm
.type trmm, @function

trmm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp            # align to 16 (6*8=48, +8 = 56, still %16=8, next is 16 after this sub)

    movsd   %xmm0, (%rsp)       # save alpha

    movq    %rdi, %r10          # m
    movq    %rsi, %r11          # n
    movq    %rdx, %r12          # A
    movq    %rcx, %r13          # B

    # i loop from 0 to m-1
    xorq    %r8, %r8            # i = 0
.Li_loop:
    # ptr to B[i][0] = B + i*n
    movq    %r8, %rax
    imulq   %r11, %rax
    leaq    (%r13,%rax,8), %r14  # r14 = &B[i][0]

    # alpha multiply B[i][*]
    vbroadcastsd (%rsp), %ymm7   # alpha in ymm7
    xorq    %r15, %r15           # j = 0
.Lalpha_vec:
    movq    %r11, %rbx
    subq    %r15, %rbx
    cmpq    $4, %rbx
    jl      .Lalpha_scalar
    vmovupd (%r14,%r15,8), %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%r15,8)
    addq    $4, %r15
    jmp     .Lalpha_vec
.Lalpha_scalar:
    cmpq    %r11, %r15
    jge     .Lalpha_done
    movsd   (%r14,%r15,8), %xmm0
    mulsd   (%rsp), %xmm0
    movsd   %xmm0, (%r14,%r15,8)
    incq    %r15
    jmp     .Lalpha_scalar
.Lalpha_done:

    # k from i+1 to m-1
    movq    %r8, %r9
    incq    %r9
    cmpq    %r10, %r9
    jge     .Lnext_i

.Lk_loop:
    # factor = alpha * A[k][i]
    movq    %r9, %rax
    imulq   %r10, %rax          # k*m
    addq    %r8, %rax           # +i
    movsd   (%r12,%rax,8), %xmm0  # A[k][i]
    mulsd   (%rsp), %xmm0       # * alpha
    vbroadcastsd %xmm0, %ymm0   # ymm0 = alpha*A[k][i] replicated

    # ptr to B[k][0]
    movq    %r9, %rax
    imulq   %r11, %rax
    leaq    (%r13,%rax,8), %rbx   # rbx = &B[k][0]

    # update B[i][j] += factor * B[k][j] for j
    xorq    %r15, %r15           # j = 0
.Lupdate_vec:
    movq    %r11, %rdx
    subq    %r15, %rdx
    cmpq    $4, %rdx
    jl      .Lupdate_scalar
    vmovupd (%r14,%r15,8), %ymm1
    vmovupd (%rbx,%r15,8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r14,%r15,8)
    addq    $4, %r15
    jmp     .Lupdate_vec
.Lupdate_scalar:
    cmpq    %r11, %r15
    jge     .Lupdate_done
    movsd   (%r14,%r15,8), %xmm1
    movsd   (%rbx,%r15,8), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%r14,%r15,8)
    incq    %r15
    jmp     .Lupdate_scalar
.Lupdate_done:

    incq    %r9
    cmpq    %r10, %r9
    jl      .Lk_loop

.Lnext_i:
    incq    %r8
    cmpq    %r10, %r8
    jl      .Li_loop

    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size trmm, .-trmm
