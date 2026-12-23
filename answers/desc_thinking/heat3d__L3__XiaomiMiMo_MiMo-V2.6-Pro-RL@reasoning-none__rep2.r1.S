/* heat3d(tsteps, n, A, B)
 * System V AMD64: rdi=tsteps, rsi=n, rdx=A, rcx=B.
 * Each timestep: B updated from A using 7-point stencil, then A updated from B.
 */

        .text
        .globl  heat3d
        .type   heat3d, @function

heat3d:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $8, %rsp

        movq    %rdi, %r12
        movq    %rsi, %r13
        movq    %rdx, %r14
        movq    %rcx, %r15

        testq   %r12, %r12
        jle     .Lret

.Ltloop:
        movq    %r14, %rdi
        movq    %r15, %rsi
        call    .Lsweep

        movq    %r15, %rdi
        movq    %r14, %rsi
        call    .Lsweep

        decq    %r12
        jg      .Ltloop

.Lret:
        addq    $8, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   heat3d, .-heat3d

.Lsweep:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $24, %rsp

        movq    %rdi, %r12
        movq    %rsi, %r15
        movq    %r13, %r11

        movq    %r11, %r13
        imulq   %r11, %r13

        movsd   .Lconst_125(%rip), %xmm8
        movsd   .Lconst_25(%rip),  %xmm9

        movq    %r11, %rdx
        shlq    $3, %rdx
        movq    %r13, %r10
        shlq    $3, %r10
        movq    %rdx, (%rsp)
        movq    %r10, 8(%rsp)

        movq    $1, %rax
.Lsi:
        cmpq    %r11, %rax
        jge     .Lsdone

        movq    %rax, %r14
        imulq   %r13, %r14

        movq    $1, %r9
.Lsj:
        cmpq    %r11, %r9
        jge     .Lsj_done

        movq    %r9, %rbx
        imulq   %r11, %rbx
        addq    %r14, %rbx

        movq    $1, %r10
.Lsk:
        cmpq    %r11, %r10
        jge     .Lsk_done

        movq    %rbx, %rdx
        addq    %r10, %rdx
        leaq    (%r12, %rdx, 8), %rdi

        movsd   (%rdi), %xmm0
        movsd   8(%rdi), %xmm1
        addsd   -8(%rdi), %xmm1

        movq    %r10, 16(%rsp)
        movq    (%rsp), %rdx
        leaq    (%rdi, %rdx), %r10
        movsd   (%r10), %xmm2
        subq    %rdx, %rdi
        movsd   (%rdi), %xmm3
        addsd   %xmm3, %xmm2
        addq    %rdx, %rdi

        movq    8(%rsp), %rdx
        leaq    (%rdi, %rdx), %r10
        movsd   (%r10), %xmm4
        subq    %rdx, %rdi
        movsd   (%rdi), %xmm5
        addsd   %xmm5, %xmm4
        addq    %rdx, %rdi

        addsd   %xmm2, %xmm1
        addsd   %xmm4, %xmm1

        movsd   %xmm0, %xmm6
        mulsd   %xmm9, %xmm6
        mulsd   %xmm8, %xmm1
        addsd   %xmm1, %xmm6

        movq    %r15, %r10
        movq    %rdi, %rdx
        subq    %r12, %rdx
        addq    %rdx, %r10
        movsd   %xmm6, (%r10)

        movq    16(%rsp), %r10
        incq    %r10
        cmpq    %r11, %r10
        jl      .Lsk

.Lsk_done:
        incq    %r9
        cmpq    %r11, %r9
        jl      .Lsj

.Lsj_done:
        incq    %rax
        cmpq    %r11, %rax
        jl      .Lsi

.Lsdone:
        addq    $24, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   .Lsweep, .- .Lsweep

        .section .rodata
        .align   8
.Lconst_125:
        .double  0.125
.Lconst_25:
        .double  0.25
