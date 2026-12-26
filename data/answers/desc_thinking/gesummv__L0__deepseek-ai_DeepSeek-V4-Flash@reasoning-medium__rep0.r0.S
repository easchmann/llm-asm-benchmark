.text
.globl gesummv
.type gesummv,@function

gesummv:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    subq    $32, %rsp
    vmovsd  %xmm0, 0(%rsp)      # alpha
    vmovsd  %xmm1, 8(%rsp)      # beta

    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # A
    movq    %rdx, %r14          # B
    movq    %rcx, %r15          # tmp
    movq    %r8,  %rbx          # x
    movq    %r9,  %rbp          # y

    xorl    %edi, %edi          # i = 0

.Louter:
    cmpq    %r12, %rdi
    jge     .Ldone

    # row offset in elements: i * n
    movq    %rdi, %rax
    imulq   %r12, %rax

    # row pointers
    leaq    (%r13,%rax,8), %rsi   # A_row
    leaq    (%r14,%rax,8), %rdx   # B_row

    vxorpd  %ymm2, %ymm2, %ymm2   # tmp accumulator vector
    vxorpd  %ymm3, %ymm3, %ymm3   # y accumulator vector
    xorl    %ecx, %ecx            # j = 0
    jmp     .Lrow_loop

.Lrow_loop:
    movq    %r12, %r8
    subq    %rcx, %r8
    cmpq    $4, %r8
    jl      .Lrow_tail

    vmovupd (%rbx,%rcx,8), %ymm4   # x[j..j+3]
    vmovupd (%rsi,%rcx,8), %ymm5   # A[i][j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    vmovupd (%rdx,%rcx,8), %ymm6   # B[i][j..j+3]
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3

    addq    $4, %rcx
    jmp     .Lrow_loop

.Lrow_tail:
    # Horizontal sum of tmp accumulator
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm5
    vunpckhpd %xmm5, %xmm5, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm7

    # Horizontal sum of y accumulator
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm5
    vunpckhpd %xmm5, %xmm5, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm8

    cmpq    %r12, %rcx
    jge     .Lrow_finish

.Ltail_loop:
    vmovsd  (%rbx,%rcx,8), %xmm4   # x[j]
    vmovsd  (%rsi,%rcx,8), %xmm5   # A[i][j]
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm7, %xmm7

    vmovsd  (%rdx,%rcx,8), %xmm6   # B[i][j]
    vmulsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm8, %xmm8

    incq    %rcx
    cmpq    %r12, %rcx
    jl      .Ltail_loop

.Lrow_finish:
    vmovsd  0(%rsp), %xmm0        # alpha
    vmovsd  8(%rsp), %xmm1        # beta

    vmulsd  %xmm0, %xmm7, %xmm0   # alpha * tmp[i]
    vmulsd  %xmm1, %xmm8, %xmm1   # beta * y[i]
    vaddsd  %xmm1, %xmm0, %xmm0   # final y[i]

    vmovsd  %xmm0, (%rbp,%rdi,8)  # store y[i]
    vmovsd  %xmm7, (%r15,%rdi,8)  # store tmp[i] (scratch)

    incq    %rdi
    jmp     .Louter

.Ldone:
    vzeroupper
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gesummv, .-gesummv
.section .note.GNU-stack,"",@progbits
