.globl sort8
.text
.type sort8,@function
sort8:
    # rdi = n, rsi = a
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rcx
    shr     $3, %rcx            # number of groups = n/8
    test    %rcx, %rcx
    jz      .Ldone

.Lgroup_loop:
    mov     (%rsi), %r8
    mov     8(%rsi), %r9
    mov     16(%rsi), %r10
    mov     24(%rsi), %r11
    mov     32(%rsi), %r12
    mov     40(%rsi), %r13
    mov     48(%rsi), %r14
    mov     56(%rsi), %r15

    # ---- Stage 1: (0,1) (2,3) (4,5) (6,7) ----
    mov     %r8, %rax
    cmp     %r9, %rax
    mov     %r8, %rdx
    cmovg   %r9, %r8
    cmovg   %rdx, %r9

    mov     %r10, %rax
    cmp     %r11, %rax
    mov     %r10, %rdx
    cmovg   %r11, %r10
    cmovg   %rdx, %r11

    mov     %r12, %rax
    cmp     %r13, %rax
    mov     %r12, %rdx
    cmovg   %r13, %r12
    cmovg   %rdx, %r13

    mov     %r14, %rax
    cmp     %r15, %rax
    mov     %r14, %rdx
    cmovg   %r15, %r14
    cmovg   %rdx, %r15

    # ---- Stage 2: (0,2) (1,3) (4,6) (5,7) ----
    mov     %r8, %rax
    cmp     %r10, %rax
    mov     %r8, %rdx
    cmovg   %r10, %r8
    cmovg   %rdx, %r10

    mov     %r9, %rax
    cmp     %r11, %rax
    mov     %r9, %rdx
    cmovg   %r11, %r9
    cmovg   %rdx, %r11

    mov     %r12, %rax
    cmp     %r14, %rax
    mov     %r12, %rdx
    cmovg   %r14, %r12
    cmovg   %rdx, %r14

    mov     %r13, %rax
    cmp     %r15, %rax
    mov     %r13, %rdx
    cmovg   %r15, %r13
    cmovg   %rdx, %r15

    # ---- Stage 3: (1,2) (5,6) (0,4) (3,7) ----
    mov     %r9, %rax
    cmp     %r10, %rax
    mov     %r9, %rdx
    cmovg   %r10, %r9
    cmovg   %rdx, %r10

    mov     %r13, %rax
    cmp     %r14, %rax
    mov     %r13, %rdx
    cmovg   %r14, %r13
    cmovg   %rdx, %r14

    mov     %r8, %rax
    cmp     %r12, %rax
    mov     %r8, %rdx
    cmovg   %r12, %r8
    cmovg   %rdx, %r12

    mov     %r11, %rax
    cmp     %r15, %rax
    mov     %r11, %rdx
    cmovg   %r15, %r11
    cmovg   %rdx, %r15

    # ---- Stage 4: (1,5) (2,6) ----
    mov     %r9, %rax
    cmp     %r13, %rax
    mov     %r9, %rdx
    cmovg   %r13, %r9
    cmovg   %rdx, %r13

    mov     %r10, %rax
    cmp     %r14, %rax
    mov     %r10, %rdx
    cmovg   %r14, %r10
    cmovg   %rdx, %r14

    # ---- Stage 5: (1,4) (3,6) ----
    mov     %r9, %rax
    cmp     %r12, %rax
    mov     %r9, %rdx
    cmovg   %r12, %r9
    cmovg   %rdx, %r12

    mov     %r11, %rax
    cmp     %r14, %rax
    mov     %r11, %rdx
    cmovg   %r14, %r11
    cmovg   %rdx, %r14

    # ---- Stage 6: (2,4) (3,5) ----
    mov     %r10, %rax
    cmp     %r12, %rax
    mov     %r10, %rdx
    cmovg   %r12, %r10
    cmovg   %rdx, %r12

    mov     %r11, %rax
    cmp     %r13, %rax
    mov     %r11, %rdx
    cmovg   %r13, %r11
    cmovg   %rdx, %r13

    # ---- Stage 7: (3,4) ----
    mov     %r11, %rax
    cmp     %r12, %rax
    mov     %r11, %rdx
    cmovg   %r12, %r11
    cmovg   %rdx, %r12

    # store back
    mov     %r8, (%rsi)
    mov     %r9, 8(%rsi)
    mov     %r10, 16(%rsi)
    mov     %r11, 24(%rsi)
    mov     %r12, 32(%rsi)
    mov     %r13, 40(%rsi)
    mov     %r14, 48(%rsi)
    mov     %r15, 56(%rsi)

    add     $64, %rsi
    dec     %rcx
    jnz     .Lgroup_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    ret
.size sort8, .-sort8
