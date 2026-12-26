.text
.globl syrk
.type syrk, @function
syrk:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # m
    movq    %rdx, %r14          # C
    movq    %rcx, %r15          # A
    vmovapd %xmm0, %xmm14       # alpha
    vmovapd %xmm1, %xmm15       # beta

    movq    %r13, %r9
    andq    $-4, %r9            # m rounded down to a multiple of 4

    movq    %r13, %r10
    shlq    $3, %r10            # A row stride in bytes
    movq    %r12, %r11
    shlq    $3, %r11            # C row stride in bytes

    xorl    %ebx, %ebx          # i = 0
    movq    %r15, %rdi          # pointer to A row i
    movq    %r14, %r8           # pointer to C row i

.Louter_loop:
    xorl    %ebp, %ebp          # j = 0
    movq    %r15, %rsi          # pointer to A row j

.Linner_loop:
    leaq    (%r8,%rbp,8), %rdx  # &C(i,j)
    xorl    %eax, %eax          # k = 0
    vxorpd  %ymm0, %ymm0, %ymm0

.Lvector_loop:
    cmpq    %r9, %rax
    jae     .Lreduce

    vmovupd (%rdi,%rax,8), %ymm1
    vmovupd (%rsi,%rax,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rax
    jmp     .Lvector_loop

.Lreduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lscalar_tail:
    cmpq    %r13, %rax
    jae     .Lupdate_c

    vmovsd  (%rdi,%rax,8), %xmm1
    vmulsd  (%rsi,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rax
    jmp     .Lscalar_tail

.Lupdate_c:
    vmulsd  %xmm14, %xmm0, %xmm0
    vmovsd  (%rdx), %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)

    incq    %rbp
    addq    %r10, %rsi
    cmpq    %rbx, %rbp
    jbe     .Linner_loop        # continue while j <= i

    incq    %rbx
    addq    %r10, %rdi
    addq    %r11, %r8
    cmpq    %r12, %rbx
    jb      .Louter_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size syrk, .-syrk
.section .note.GNU-stack,"",@progbits
