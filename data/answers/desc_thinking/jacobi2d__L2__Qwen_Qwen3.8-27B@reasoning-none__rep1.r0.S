    .file   "jacobi2d.s"
    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

    .p2align 4
jacobi2d:
    # %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    mov     %rsp, %rbp

    mov     %rdi, %r12      # tsteps
    mov     %rsi, %r13      # n
    mov     %rdx, %r14      # A
    mov     %rcx, %r15      # B

    test    %r12, %r12
    jle     .Lend

.Lstep_loop:
    # Pass 1: Compute B from A
    mov     $1, %r11        # i
    mov     %r13, %r8
    dec     %r8             # r8 = n - 1

.Lrow1:
    cmp     %r8, %r11
    jge     .Lrow1_done

    mov     $1, %r10        # j
    mov     %r11, %rax
    imul    %r13, %rax      # rax = i * n

.Lcol1:
    cmp     %r8, %r10
    jge     .Lcol1_done

    mov     %rax, %r9
    add     %r10, %r9       # r9 = i*n + j

    movsd   (%r14, %r9, 8), %xmm0
    movsd   -8(%r14, %r9, 8), %xmm1
    movsd   8(%r14, %r9, 8), %xmm2

    mov     %rax, %rax
    add     %r13, %rax
    add     %r10, %rax
    movsd   (%r14, %rax, 8), %xmm3

    mov     %r9, %rax
    sub     %r13, %rax
    movsd   (%r14, %rax, 8), %xmm4

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0

    movsd   .LC0(%rip), %xmm1
    mulsd   %xmm1, %xmm0

    mov     %r9, %rax
    movsd   %xmm0, (%r15, %rax, 8)

    inc     %r10
    jmp     .Lcol1

.Lcol1_done:
    inc     %r11
    jmp     .Lrow1

.Lrow1_done:
    # Pass 2: Compute A from B
    mov     $1, %r11
    mov     %r13, %r8
    dec     %r8

.Lrow2:
    cmp     %r8, %r11
    jge     .Lrow2_done

    mov     $1, %r10
    mov     %r11, %rax
    imul    %r13, %rax

.Lcol2:
    cmp     %r8, %r10
    jge     .Lcol2_done

    mov     %rax, %r9
    add     %r10, %r9

    movsd   (%r15, %r9, 8), %xmm0
    movsd   -8(%r15, %r9, 8), %xmm1
    movsd   8(%r15, %r9, 8), %xmm2

    mov     %rax, %rax
    add     %r13, %rax
    add     %r10, %rax
    movsd   (%r15, %rax, 8), %xmm3

    mov     %r9, %rax
    sub     %r13, %rax
    movsd   (%r15, %rax, 8), %xmm4

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0

    movsd   .LC0(%rip), %xmm1
    mulsd   %xmm1, %xmm0

    mov     %r9, %rax
    movsd   %xmm0, (%r14, %rax, 8)

    inc     %r10
    jmp     .Lcol2

.Lcol2_done:
    inc     %r11
    jmp     .Lrow2

.Lrow2_done:
    dec     %r12
    jg      .Lstep_loop

.Lend:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    ret

    .section .rodata
.LC0:
    .double 0.2
    .section .text
