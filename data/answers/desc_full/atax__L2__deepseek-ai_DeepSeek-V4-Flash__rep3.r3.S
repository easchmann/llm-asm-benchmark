    .text
    .globl atax
    .type atax, @function

atax:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12          # m
    mov     %rsi, %r13          # n
    mov     %rdx, %r14          # A
    mov     %rcx, %r15          # x
    mov     %r8, %rbx           # y
    mov     %r9, %r10           # tmp

    # Step 1: tmp = A * x  (length m)
    xor     %r11, %r11          # i = 0
.Ltmp_loop:
    cmp     %r12, %r11
    jge     .Ltmp_done

    xorpd   %xmm0, %xmm0        # sum = 0.0
    xor     %rcx, %rcx          # j = 0
    mov     %r14, %rax
    imul    %r13, %r11, %rdi
    shl     $3, %rdi
    add     %rdi, %rax          # row pointer = A + i*n*8

.Ldot_loop:
    cmp     %r13, %rcx
    jge     .Ldot_done

    # scalar computation for each element
    movsd   (%rax, %rcx, 8), %xmm1
    movsd   (%r15, %rcx, 8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %rcx
    jmp     .Ldot_loop

.Ldot_done:
    # store sum to tmp[i]
    movsd   %xmm0, (%r10, %r11, 8)
    inc     %r11
    jmp     .Ltmp_loop

.Ltmp_done:

    # Step 2: y = A^T * tmp  (length n)
    xor     %r11, %r11          # j = 0
.Ly_loop:
    cmp     %r13, %r11
    jge     .Ly_done

    xorpd   %xmm0, %xmm0        # sum = 0.0
    xor     %rcx, %rcx          # i = 0

.Ly_inner:
    cmp     %r12, %rcx
    jge     .Ly_inner_done
    mov     %r14, %rax
    imul    %r13, %rcx, %rdi
    add     %r11, %rdi
    movsd   (%rax, %rdi, 8), %xmm1     # A[i*n + j]
    movsd   (%r10, %rcx, 8), %xmm2     # tmp[i]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %rcx
    jmp     .Ly_inner

.Ly_inner_done:
    movsd   %xmm0, (%rbx, %r11, 8)
    inc     %r11
    jmp     .Ly_loop

.Ly_done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size atax, .-atax
