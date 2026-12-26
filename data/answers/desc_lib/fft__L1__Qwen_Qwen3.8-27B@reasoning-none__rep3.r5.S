    .globl fft
    .text

fft:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %rax

    movq    %rdi, %rbx
    movq    %rsi, %r12
    movq    %rdx, %r13
    movq    %rcx, %r14

    cmpq    $1, %rbx
    je      .Ln1

    movq    %rsp, %r15

    movq    %rbx, %rax
    shlq    $4, %rax
    subq    %rax, %rsp
    andq    $-16, %rsp
    movq    %rsp, %r10

    movq    %rbx, %rax
    shrq    $1, %rax
    movq    %rax, %rcx
    shlq    $4, %rcx
    movq    %r12, %rsi
    movq    %r10, %rdi
    rep movsb

    movq    %rbx, %rax
    shrq    $1, %rax
    movq    %rax, %r11

    movq    $0x8000000000000000, %rax
    movq    %rax, %xmm3
    shufpd  $0, %xmm3, %xmm3

    movq    %r10, %rdi
    movq    %rbx, %rax
    shll    $3, %eax
    addq    %rax, %rdi
    movq    %r12, %rsi

    .Lsign_loop:
        testq   $0, %r11
        jz      .Lsign_done
        movupd  (%rsi), %xmm0
        xorps   %xmm3, %xmm0
        movupd  %xmm0, (%rdi)
        addq    $16, %rsi
        addq    $16, %rdi
        decq    %r11
    .Lsign_done:

    movq    $0, %r11
    movq    %r10, %r10_save

    .Lk_loop:
        cmpq    %rbx, %r11
        jge     .Lk_done

        xorpd   %xmm0, %xmm0
        xorpd   %xmm1, %xmm1

        movq    %r11, %r9
        movq    $0, %r8

        .Lj_loop:
            cmpq    %rbx, %r8
            jge     .Lj_done

            movq    %r8, %rax
            imulq   %r9, %rax
            divq    %rbx, %rax
            movq    %rdx, %r10

            movq    %r8, %rax
            shll    $4, %eax
            addq    %r13, %rax
            movsd   (%rax), %xmm2
            movsd   8(%rax), %xmm7

            movq    %r10, %rax
            shll    $4, %eax
            addq    %r10_save, %rax
            movsd   (%rax), %xmm4
            movsd   8(%rax), %xmm5

            movsd   %xmm2, %xmm6
            mulsd   %xmm4, %xmm6
            movsd   %xmm7, %xmm5_save
            mulsd   %xmm5, %xmm5_save
            subsd   %xmm5_save, %xmm6

            movsd   %xmm2, %xmm5_save
            mulsd   %xmm5, %xmm5_save
            movsd   %xmm7, %xmm8
            mulsd   %xmm4, %xmm8
            addsd   %xmm8, %xmm5_save

            addsd   %xmm6, %xmm0
            addsd   %xmm5_save, %xmm1

            incq    %r8
        .Lj_done:

        movq    %r9, %rax
        shll    $4, %eax
        addq    %r14, %rax
        movsd   %xmm0, (%rax)
        movsd   %xmm1, 8(%rax)

        incq    %r11
    .Lk_done:

    movq    %r15, %rsp
    popq    %rax
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbx
    leave
    ret

.Ln1:
    movq    (%rdx), %rax
    movq    8(%rdx), %rcx
    movq    %rax, (%r14)
    movq    %rcx, 8(%r14)
    popq    %rax
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbx
    leave
    ret
