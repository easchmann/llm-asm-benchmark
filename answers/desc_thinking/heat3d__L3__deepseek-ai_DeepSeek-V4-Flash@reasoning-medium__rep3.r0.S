        .text
        .globl  heat3d
heat3d:
        # Save callee-saved registers
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # Move arguments:
        #   rdi = tsteps, rsi = n, rdx = A, rcx = B
        movq    %rdi, %r15          # tsteps
        movq    %rsi, %rbx          # n
        movq    %rdx, %r13          # A
        movq    %rcx, %r14          # B

        # Compute n-2 (interior limit)
        movq    %rbx, %rax
        subq    $2, %rax
        movq    %rax, %rbp          # rbp = n-2

        # Compute n*n (plane size in elements)
        movq    %rbx, %rax
        imulq   %rbx, %rax
        movq    %rax, %r12          # r12 = n*n

        # Load constants 0.125 and 0.25
        movsd   const_125(%rip), %xmm8
        movsd   const_25(%rip), %xmm9

        # Outer loop over tsteps
.step_loop:
        cmpq    $0, %r15
        jle     .step_end

        # B ← stencil(A)
        STENCIL r13, r14
        # A ← stencil(B)
        STENCIL r14, r13

        decq    %r15
        jmp     .step_loop
.step_end:

        # Restore callee-saved registers
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        # Macro performs one inner sweep:
        #   for i=1..n-2, j=1..n-2, k=1..n-2:
        #       result = 0.25*center + 0.125*sum_of_six_neighbors
        #       dst[offset] = result
        .macro STENCIL src, dst
        movq    \src, %rsi          # source base pointer
        movq    \dst, %rdi          # destination base pointer

        # i loop
        movq    $1, %r8
.Li_loop:
        cmpq    %rbp, %r8
        jg      .Li_end
        # i_offset = i * n*n
        movq    %r8, %rax
        imulq   %r12, %rax
        movq    %rax, %r11          # r11 = i_offset

        # j loop
        movq    $1, %r9
.Lj_loop:
        cmpq    %rbp, %r9
        jg      .Lj_end
        # base_offset = i_offset + j*n
        movq    %r9, %rax
        imulq   %rbx, %rax
        addq    %r11, %rax
        movq    %rax, %rcx          # rcx = base_offset

        # k loop
        movq    $1, %r10
.Lk_loop:
        cmpq    %rbp, %r10
        jg      .Lk_end

        # offset = base_offset + k
        movq    %rcx, %rdx
        addq    %r10, %rdx          # rdx = offset

        # Load center
        movsd   (%rsi,%rdx,8), %xmm0

        # sum = 0
        xorpd   %xmm1, %xmm1

        # left_i
        movq    %rdx, %rax
        subq    %r12, %rax
        movsd   (%rsi,%rax,8), %xmm2
        addsd   %xmm2, %xmm1

        # right_i
        movq    %rdx, %rax
        addq    %r12, %rax
        movsd   (%rsi,%rax,8), %xmm2
        addsd   %xmm2, %xmm1

        # left_j
        movq    %rdx, %rax
        subq    %rbx, %rax
        movsd   (%rsi,%rax,8), %xmm2
        addsd   %xmm2, %xmm1

        # right_j
        movq    %rdx, %rax
        addq    %rbx, %rax
        movsd   (%rsi,%rax,8), %xmm2
        addsd   %xmm2, %xmm1

        # left_k
        movq    %rdx, %rax
        decq    %rax
        movsd   (%rsi,%rax,8), %xmm2
        addsd   %xmm2, %xmm1

        # right_k
        movq    %rdx, %rax
        incq    %rax
        movsd   (%rsi,%rax,8), %xmm2
        addsd   %xmm2, %xmm1

        # result = 0.25*center + 0.125*sum
        mulsd   %xmm9, %xmm0        # center * 0.25
        mulsd   %xmm8, %xmm1        # sum * 0.125
        addsd   %xmm0, %xmm1

        # store to destination
        movsd   %xmm1, (%rdi,%rdx,8)

        incq    %r10
        jmp     .Lk_loop
.Lk_end:
        incq    %r9
        jmp     .Lj_loop
.Lj_end:
        incq    %r8
        jmp     .Li_loop
.Li_end:
        .endm

        .section .rodata
        .align  8
const_125:
        .double 0.125
const_25:
        .double 0.25
