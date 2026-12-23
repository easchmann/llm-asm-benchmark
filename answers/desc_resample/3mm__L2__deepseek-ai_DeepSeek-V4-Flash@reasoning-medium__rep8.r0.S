/* mm3 function: Compute G = (A*B)*(C*D) using three matrix multiplications.
   E and F are used as scratch to hold intermediate products. */

        .text
        .globl mm3

/* Macro to compute matrix multiplication:
   out = left * right
   left: rows x inner, right: inner x cols, out: rows x cols
   arguments:
     \rows   - row count (register)
     \cols   - column count (register)
     \inner  - reduction count (register)
     \out    - pointer to output (register)
     \left   - pointer to left matrix (register)
     \right  - pointer to right matrix (register)
   Uses registers: r8-r11, rcx, rax, xmm0-xmm2.  */
        .macro matmul rows, cols, inner, out, left, right
        xorl %r8d, %r8d                  /* i = 0 */
.Lloop_i_\@:
        cmpq \rows, %r8
        jge .Lend_i_\@
        xorl %r9d, %r9d                  /* j = 0 */
.Lloop_j_\@:
        cmpq \cols, %r9
        jge .Lend_j_\@
        xorpd %xmm0, %xmm0               /* sum = 0.0 */
        xorl %r10d, %r10d                /* k = 0 */
.Lloop_k_\@:
        cmpq \inner, %r10
        jge .Lend_k_\@
        /* left index = i*inner + k */
        movq %r8, %rax
        imulq \inner, %rax
        addq %r10, %rax
        movq \left, %rcx
        movsd (%rcx,%rax,8), %xmm1
        /* right index = k*cols + j */
        movq %r10, %rax
        imulq \cols, %rax
        addq %r9, %rax
        movq \right, %rcx
        movsd (%rcx,%rax,8), %xmm2
        mulsd %xmm1, %xmm2
        addsd %xmm2, %xmm0
        incq %r10
        jmp .Lloop_k_\@
.Lend_k_\@:
        /* out index = i*cols + j */
        movq %r8, %rax
        imulq \cols, %rax
        addq %r9, %rax
        movq \out, %rcx
        movsd %xmm0, (%rcx,%rax,8)
        incq %r9
        jmp .Lloop_j_\@
.Lend_j_\@:
        incq %r8
        jmp .Lloop_i_\@
.Lend_i_\@:
        .endm

mm3:
        pushq %rbp
        pushq %rbx
        pushq %r12
        pushq %r13
        pushq %r14
        pushq %r15
        subq $64, %rsp

        /* Save pointer arguments from the stack into local slots.
           After the prologue, the original stack arguments are
           offset from %rsp by 120, 128, 136, 144, 152, 160. */
        movq 120(%rsp), %rax   /* A */
        movq %rax, 0(%rsp)
        movq 128(%rsp), %rax   /* B */
        movq %rax, 8(%rsp)
        movq 136(%rsp), %rax   /* F */
        movq %rax, 16(%rsp)
        movq 144(%rsp), %rax   /* C */
        movq %rax, 24(%rsp)
        movq 152(%rsp), %rax   /* D */
        movq %rax, 32(%rsp)
        movq 160(%rsp), %rax   /* G */
        movq %rax, 40(%rsp)

        /* Move size arguments into callee-saved registers */
        movq %rdi, %rbx        /* ni */
        movq %rsi, %rbp        /* nj */
        movq %rdx, %r12        /* nk */
        movq %rcx, %r13        /* nl */
        movq %r8,  %r14        /* nm */
        movq %r9,  %r15        /* E */

        /* 1. E = A * B   (ni x nk) times (nk x nj) -> ni x nj */
        movq %r15, %rdi        /* out = E */
        movq 0(%rsp), %rsi     /* left = A */
        movq 8(%rsp), %rdx     /* right = B */
        matmul %rbx, %rbp, %r12, %rdi, %rsi, %rdx

        /* 2. F = C * D   (nj x nm) times (nm x nl) -> nj x nl */
        movq 16(%rsp), %rdi    /* out = F */
        movq 24(%rsp), %rsi    /* left = C */
        movq 32(%rsp), %rdx    /* right = D */
        matmul %rbp, %r13, %r14, %rdi, %rsi, %rdx

        /* 3. G = E * F   (ni x nj) times (nj x nl) -> ni x nl */
        movq 40(%rsp), %rdi    /* out = G */
        movq %r15, %rsi        /* left = E */
        movq 16(%rsp), %rdx    /* right = F */
        matmul %rbx, %r13, %rbp, %rdi, %rsi, %rdx

        /* Epilogue */
        addq $64, %rsp
        popq %r15
        popq %r14
        popq %r13
        popq %r12
        popq %rbx
        popq %rbp
        ret
