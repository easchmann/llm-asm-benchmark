        .text
        .globl mm2
mm2:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        movq    56(%rsp), %r10          # B
        movq    64(%rsp), %r11          # C
        # ---- phase 1: tmp = alpha * A*B ----
        leaq    (,%rsi,8), %rbx         # stride of B rows
        xorq    %r12, %r12
.L1i:
        cmpq    %rdi, %r12
        jge     .L1done
        movq    %r12, %rax
        imulq   %rdx, %rax
        leaq    (%r9,%rax,8), %rax      # A row
        movq    %r12, %r15
        imulq   %rsi, %r15
        leaq    (%r8,%r15,8), %r15      # tmp row
        xorq    %r13, %r13
.L1j:
        cmpq    %rsi, %r13
        jge     .L1jend
        xorpd   %xmm2, %xmm2
        leaq    (%r10,%r13,8), %rbp
        xorq    %r14, %r14
.L1k:
        cmpq    %rdx, %r14
        jge     .L1kend
        movsd   (%rax,%r14,8), %xmm3
        mulsd   (%rbp), %xmm3
        addsd   %xmm3, %xmm2
        addq    %rbx, %rbp
        incq    %r14
        jmp     .L1k
.L1kend:
        mulsd   %xmm0, %xmm2
        movsd   %xmm2, (%r15,%r13,8)
        incq    %r13
        jmp     .L1j
.L1jend:
        incq    %r12
        jmp     .L1i
.L1done:
        # ---- phase 2: D = beta*D + tmp*C ----
        movq    72(%rsp), %r10          # D
        leaq    (,%rcx,8), %rbx         # stride of C rows
        xorq    %r12, %r12
.L2i:
        cmpq    %rdi, %r12
        jge     .L2done
        movq    %r12, %rax
        imulq   %rsi, %rax
        leaq    (%r8,%rax,8), %rax      # tmp row
        movq    %r12, %r15
        imulq   %rcx, %r15
        leaq    (%r10,%r15,8), %r15     # D row
        xorq    %r13, %r13
.L2j:
        cmpq    %rcx, %r13
        jge     .L2jend
        xorpd   %xmm2, %xmm2
        leaq    (%r11,%r13,8), %rbp
        xorq    %r14, %r14
.L2k:
        cmpq    %rsi, %r14
        jge     .L2kend
        movsd   (%rax,%r14,8), %xmm3
        mulsd   (%rbp), %xmm3
        addsd   %xmm3, %xmm2
        addq    %rbx, %rbp
        incq    %r14
        jmp     .L2k
.L2kend:
        movsd   (%r15,%r13,8), %xmm3
        mulsd   %xmm1, %xmm3
        addsd   %xmm2, %xmm3
        movsd   %xmm3, (%r15,%r13,8)
        incq    %r13
        jmp     .L2j
.L2jend:
        incq    %r12
        jmp     .L2i
.L2done:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .section .note.GNU-stack,"",@progbits
