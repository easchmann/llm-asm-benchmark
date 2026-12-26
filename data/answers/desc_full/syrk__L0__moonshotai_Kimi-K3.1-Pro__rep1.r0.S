        .text
        .globl  syrk
        .type   syrk, @function
syrk:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              # n
        movq    %rsi, %r13              # m
        movq    %rdx, %r14              # C
        movq    %rcx, %r15              # A

        vbroadcastsd %xmm0, %ymm8       # alpha
        vbroadcastsd %xmm1, %ymm9       # beta
        leaq    (,%r13,8), %r9          # m * sizeof(double)

        xorl    %ebx, %ebx              # i = 0

.Lrow_loop:
        # Form pointers to C[i,0] and A[i,0].
        movq    %rbx, %rax
        imulq   %r12, %rax
        leaq    (%r14,%rax,8), %r10

        movq    %rbx, %rax
        imulq   %r13, %rax
        leaq    (%r15,%rax,8), %r11     # A_i

        movq    %r10, %r8               # current C element
        movq    %r15, %rsi              # A[j,0], initially j = 0
        xorl    %ebp, %ebp              # j = 0

.Lblock_test:
        # A full block is possible when i - j >= 3.
        movq    %rbx, %rax
        subq    %rbp, %rax
        cmpq    $3, %rax
        jl      .Ltail_entry

        # Process C[i,j..j+3] together.  Each lane retains the
        # original per-element operation ordering over k.
        leaq    (%rsi,%r9), %rdi        # A[j+1,0]
        leaq    (%rdi,%r9), %rcx        # A[j+2,0]
        leaq    (%rcx,%r9), %rdx        # A[j+3,0]

        vmovupd (%r8), %ymm0
        vmulpd  %ymm9, %ymm0, %ymm0     # C * beta
        xorl    %eax, %eax              # k = 0

.Lblock_k_loop:
        vmulsd  (%r11,%rax,8), %xmm8, %xmm3
        vbroadcastsd %xmm3, %ymm3       # alpha * A[i,k]

        vmovsd  (%rsi,%rax,8), %xmm4
        vmovhpd (%rdi,%rax,8), %xmm4, %xmm4
        vmovsd  (%rcx,%rax,8), %xmm5
        vmovhpd (%rdx,%rax,8), %xmm5, %xmm5
        vinsertf128 $1, %xmm5, %ymm4, %ymm4

        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0

        incq    %rax
        cmpq    %r13, %rax
        jb      .Lblock_k_loop

        vmovupd %ymm0, (%r8)
        addq    $32, %r8

        # Advance A[j,0] by four rows.
        addq    %r9, %rsi
        addq    %r9, %rsi
        addq    %r9, %rsi
        addq    %r9, %rsi
        addq    $4, %rbp
        jmp     .Lblock_test

.Ltail_entry:
        cmpq    %rbx, %rbp
        jg      .Lrow_done

.Ltail_j_loop:
        vmulsd  (%r8), %xmm9, %xmm0     # C[i,j] * beta
        xorl    %eax, %eax              # k = 0

.Ltail_k_loop:
        vmulsd  (%r11,%rax,8), %xmm8, %xmm3
        vmulsd  (%rsi,%rax,8), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm0, %xmm0

        incq    %rax
        cmpq    %r13, %rax
        jb      .Ltail_k_loop

        vmovsd  %xmm0, (%r8)
        addq    $8, %r8
        addq    %r9, %rsi
        incq    %rbp
        cmpq    %rbx, %rbp
        jle     .Ltail_j_loop

.Lrow_done:
        incq    %rbx
        cmpq    %r12, %rbx
        jb      .Lrow_loop

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   syrk, .-syrk
        .section .note.GNU-stack,"",@progbits
