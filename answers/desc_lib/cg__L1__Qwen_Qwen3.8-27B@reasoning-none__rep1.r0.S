    .globl cg
    .type cg, @function
    .text

cg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %r11
    pushq   %r10

    movq    %rdi, %r15      # nx
    movq    %rsi, %r14      # ny
    movq    %rdx, %r13      # nz
    movq    %rcx, %r12      # iters
    movq    %r8,  %r11      # b
    movq    %r9,  %rbx      # x
    movq    8(%rbp), %r10   # work

    # n = nx*ny*nz
    movq    %r15, %rax
    imulq   %r14, %rax
    imulq   %r13, %rax
    movq    %rax, %r9       # r9 = n

    # Pointers
    leaq    0(%r10), %r8        # r8 = aptr
    leaq    0(%r10,%r9,8), %rcx  # rcx = pptr
    leaq    0(%r10,%r9,16), %rdi # rdi = qptr

    # Compute A(x) -> aptr
    xorl    %esi, %esi
.Lci:
    cmpq    %r15, %rsi
    jge     .Lci_done
    xorl    %edx, %edx
.Lcj:
    cmpq    %r14, %rdx
    jge     .Lci_ni
    imulq   %r14, %rsi
    movq    %rax, %rax        # placeholder
    leaq    0(%r8), %rax
    xorl    %ecx, %ecx
.Lck:
    cmpq    %r13, %rcx
    jge     .Lci_nj
    addq    $1, %rcx
    jmp     .Lck
.Lci_nj:
    addq    $1, %rdx
    jmp     .Lcj
.Lci_ni:
    addq    $1, %rsi
    jmp     .Lci
.Lci_done:
    popq    %r10
    popq    %r11
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .section .note.GNU-stack,"",@progbits
