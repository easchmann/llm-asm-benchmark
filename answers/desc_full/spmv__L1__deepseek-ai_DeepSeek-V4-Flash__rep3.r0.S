    .text
    .globl spmv
    .type spmv, @function

spmv:
    push   %rbp
    mov    %rsp, %rbp
    mov    16(%rbp), %r10          # y
    xor    %r11, %r11              # i = 0

.Lrow_loop:
    cmp    %rdi, %r11
    jge    .Ldone

    mov    (%rdx,%r11,8), %r12     # rowptr[i]
    mov    8(%rdx,%r11,8), %r13    # rowptr[i+1]
    cmp    %r12, %r13
    je     .Lempty_row

    vxorpd %ymm0, %ymm0, %ymm0     # sum = 0
    mov    %r12, %r14              # k

    # main loop, 4 at a time
.Lnz_loop:
    lea    4(%r14), %rax
    cmp    %rax, %r13
    jl     .Ltail

    # load 4 col indices
    mov    (%rcx,%r14,8), %rax
    mov    8(%rcx,%r14,8), %rbx
    mov    16(%rcx,%r14,8), %rsi
    mov    24(%rcx,%r14,8), %rdi

    vmovupd (%r8,%r14,8), %ymm1    # val[k..k+3]
    vmovupd (%r9,%rax,8), %xmm2    # x[col0]
    vmovupd (%r9,%rbx,8), %xmm3    # x[col1]
    vmovupd (%r9,%rsi,8), %xmm4    # x[col2]
    vmovupd (%r9,%rdi,8), %xmm5    # x[col3]

    vinsertf128 $1, %xmm3, %ymm2, %ymm2
    vinsertf128 $1, %xmm5, %ymm4, %ymm4
    vperm2f128 $0x30, %ymm4, %ymm2, %ymm2   # [x0,x1,x2,x3]
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    add    $4, %r14
    jmp    .Lnz_loop

.Ltail:
    # reduce ymm0 to scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # scalar tail
.Ltail_scalar:
    cmp    %r13, %r14
    jge    .Lstore
    mov    (%rcx,%r14,8), %rax
    movsd  (%r8,%r14,8), %xmm1
    mulsd  (%r9,%rax,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc    %r14
    jmp    .Ltail_scalar

.Lstore:
    movsd  %xmm0, (%r10,%r11,8)
    inc    %r11
    jmp    .Lrow_loop

.Lempty_row:
    movq   $0, (%r10,%r11,8)
    inc    %r11
    jmp    .Lrow_loop

.Ldone:
    pop    %rbp
    ret
    .size spmv, .-spmv
