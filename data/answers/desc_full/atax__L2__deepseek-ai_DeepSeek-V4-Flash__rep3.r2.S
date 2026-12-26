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
    sub     $8, %rsp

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

    vxorpd  %ymm0, %ymm0, %ymm0   # sum = 0.0
    xor     %rcx, %rcx          # j = 0
    mov     %r14, %rax
    imul    %r13, %r11, %rdi
    add     %rdi, %rax          # row pointer = A + i*n

.Ldot_loop:
    cmp     %r13, %rcx
    jge     .Ldot_done

    # vectorized 4 doubles at a time if possible
    mov     %r13, %r9
    sub     %rcx, %r9
    cmp     $4, %r9
    jl      .Lscalar_part       # if less than 4 elements left, scalar

    vmovupd (%rax, %rcx, 8), %ymm1
    vmovupd (%r15, %rcx, 8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %rcx
    jmp     .Ldot_loop

.Lscalar_part:
    cmp     %r13, %rcx
    jge     .Ldot_done
    vmovsd  (%rax, %rcx, 8), %xmm1
    vmovsd  (%r15, %rcx, 8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rcx
    jmp     .Lscalar_part

.Ldot_done:
    # store lower double of ymm0 (sum) to tmp[i]
    vmovsd  %xmm0, (%r10, %r11, 8)
    inc     %r11
    jmp     .Ltmp_loop

.Ltmp_done:

    # Step 2: y = A^T * tmp  (length n)
    xor     %r11, %r11          # j = 0
.Ly_loop:
    cmp     %r13, %r11
    jge     .Ly_done

    vxorpd  %xmm0, %xmm0, %xmm0   # sum = 0.0
    xor     %rcx, %rcx          # i = 0

.Ly_inner:
    cmp     %r12, %rcx
    jge     .Ly_inner_done
    mov     %r14, %rax
    imul    %r13, %rcx, %rdi
    add     %r11, %rdi
    vmovsd  (%rax, %rdi, 8), %xmm1     # A[i*n + j]
    vmovsd  (%r10, %rcx, 8), %xmm2     # tmp[i]
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rcx
    jmp     .Ly_inner

.Ly_inner_done:
    vmovsd  %xmm0, (%rbx, %r11, 8)
    inc     %r11
    jmp     .Ly_loop

.Ly_done:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size atax, .-atax
