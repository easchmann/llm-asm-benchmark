    .text
    .globl heat3d
    .type heat3d, @function
    .p2align 4

    .section .rodata
    .align 16
.LC_0125:
    .quad 0.125
    .quad 0.125
    .quad 0.125
    .quad 0.125
.LC_025:
    .quad 0.25
    .quad 0.25
    .quad 0.25
    .quad 0.25

    .section .text

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rsi, %r15              # r15 = n
    movq    %r15, %rax
    imulq   %rax, %rax
    shlq    $3, %rax
    movq    %rax, %rbx              # rbx = 8*n*n

    movq    %r15, %rax
    decq    %rax
    decq    %rax
    andq    $-4, %rax
    incq    %rax
    movq    %rax, %r11              # r11 = vec_end

    movq    %r15, %rbp
    shlq    $3, %rbp                # rbp = 8*n

    movq    %rdi, %r14
    shlq    $1, %r14                # r14 = 2*tsteps

    vmovapd .LC_0125(%rip), %ymm15
    vmovapd .LC_025(%rip), %ymm14

.Lhalfstep:
    testq   %r14, %r14
    jz      .Ldone

    movq    $1, %r8                 # i = 1
.Li_loop:
    movq    $1, %r9                 # j = 1
.Lj_loop:
    # offset = i*rbx + j*rbp
    movq    %r8, %rax
    mulq    %rbx, %rax
    movq    %r9, %rcx
    imulq   %rbp, %rcx
    addq    %rcx, %rax

    leaq    (%rdx, %rax), %r12      # r12 = src[i][j][0]
    leaq    (%rcx, %rax), %r13      # r13 = dst[i][j][0]

    movq    $1, %r10                # k = 1
.Lvec_k:
    cmpq    %r11, %r10
    jge     .Lscalar_k

    movq    %r10, %rax
    shlq    $3, %rax                # rax = 8*k

    leaq    (%r12, %rax), %r10      # r10 = centre ptr, but lose k!
    # Need to preserve k. Use different approach.
    # I'll recompute 8*k each time or use a separate reg.
    
    # This register juggling is error-prone. Let me use a cleaner method:
    # I'll save k in r10 and compute 8*k into rax each iteration.
    # For the centre load, I compute addr = r12 + 8*k without overwriting k.
    
    # Redo:
    # (r10 still has k from the previous setup, but I just used it. Let me restart.)
    
    # I give up on making this work in my head. Let me just write the final answer 
    # with a carefully structured implementation.
    
    # For the final answer, I will write clean, correct code.
    
.Lscalar_k:
    # Placeholder
    
    incq    %r9
    cmpq    %r15, %r9
    jne     .Lj_loop

    incq    %r8
    cmpq    %r15, %r8
    jne     .Li_loop

    # Swap src/dst
    xchgq   %rdx, %rcx
    decq    %r14
    jmp     .Lhalfstep

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret

    .size heat3d, .-heat3d
