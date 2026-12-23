.section .text
.align 16
.globl sort8
.type sort8, @function
sort8:
    # Save callee-saved registers we use (r12-r15)
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # rdi = n (number of elements, multiple of 8)
    # rsi = a (pointer to array of long)
    mov     %rdi, %rcx
    shr     $3, %rcx                 # rcx = n / 8 (number of groups)
    test    %rcx, %rcx
    jz      .Lend

.Lloop:
    # Load 8 elements into r8-r15
    mov     (%rsi), %r8
    mov     8(%rsi), %r9
    mov     16(%rsi), %r10
    mov     24(%rsi), %r11
    mov     32(%rsi), %r12
    mov     40(%rsi), %r13
    mov     48(%rsi), %r14
    mov     56(%rsi), %r15

    # Sorting network for 8 elements (19 comparators)
    # Each comparator: if (a > b) swap(a,b)
    # We use rax as temporary and cmovg for conditional swap.

    # Stage 1
    # (0,1) r8,r9
    cmp     %r9, %r8
    cmovg   %r9, %rax
    cmovg   %r8, %r9
    cmovg   %rax, %r8
    # (2,3) r10,r11
    cmp     %r11, %r10
    cmovg   %r11, %rax
    cmovg   %r10, %r11
    cmovg   %rax, %r10
    # (4,5) r12,r13
    cmp     %r13, %r12
    cmovg   %r13, %rax
    cmovg   %r12, %r13
    cmovg   %rax, %r12
    # (6,7) r14,r15
    cmp     %r15, %r14
    cmovg   %r15, %rax
    cmovg   %r14, %r15
    cmovg   %rax, %r14

    # Stage 2
    # (0,2) r8,r10
    cmp     %r10, %r8
    cmovg   %r10, %rax
    cmovg   %r8, %r10
    cmovg   %rax, %r8
    # (1,3) r9,r11
    cmp     %r11, %r9
    cmovg   %r11, %rax
    cmovg   %r9, %r11
    cmovg   %rax, %r9
    # (4,6) r12,r14
    cmp     %r14, %r12
    cmovg   %r14, %rax
    cmovg   %r12, %r14
    cmovg   %rax, %r12
    # (5,7) r13,r15
    cmp     %r15, %r13
    cmovg   %r15, %rax
    cmovg   %r13, %r15
    cmovg   %rax, %r13

    # Stage 3
    # (1,2) r9,r10
    cmp     %r10, %r9
    cmovg   %r10, %rax
    cmovg   %r9, %r10
    cmovg   %rax, %r9
    # (5,6) r13,r14
    cmp     %r14, %r13
    cmovg   %r14, %rax
    cmovg   %r13, %r14
    cmovg   %rax, %r13
    # (0,4) r8,r12
    cmp     %r12, %r8
    cmovg   %r12, %rax
    cmovg   %r8, %r12
    cmovg   %rax, %r8
    # (3,7) r11,r15
    cmp     %r15, %r11
    cmovg   %r15, %rax
    cmovg   %r11, %r15
    cmovg   %rax, %r11

    # Stage 4
    # (1,5) r9,r13
    cmp     %r13, %r9
    cmovg   %r13, %rax
    cmovg   %r9, %r13
    cmovg   %rax, %r9
    # (2,6) r10,r14
    cmp     %r14, %r10
    cmovg   %r14, %rax
    cmovg   %r10, %r14
    cmovg   %rax, %r10

    # Stage 5
    # (1,4) r9,r12
    cmp     %r12, %r9
    cmovg   %r12, %rax
    cmovg   %r9, %r12
    cmovg   %rax, %r9
    # (3,6) r11,r14
    cmp     %r14, %r11
    cmovg   %r14, %rax
    cmovg   %r11, %r14
    cmovg   %rax, %r11

    # Stage 6
    # (2,4) r10,r12
    cmp     %r12, %r10
    cmovg   %r12, %rax
    cmovg   %r10, %r12
    cmovg   %rax, %r10
    # (3,5) r11,r13
    cmp     %r13, %r11
    cmovg   %r13, %rax
    cmovg   %r11, %r13
    cmovg   %rax, %r11

    # Stage 7
    # (3,4) r11,r12
    cmp     %r12, %r11
    cmovg   %r12, %rax
    cmovg   %r11, %r12
    cmovg   %rax, %r11

    # Store sorted elements back
    mov     %r8, (%rsi)
    mov     %r9, 8(%rsi)
    mov     %r10, 16(%rsi)
    mov     %r11, 24(%rsi)
    mov     %r12, 32(%rsi)
    mov     %r13, 40(%rsi)
    mov     %r14, 48(%rsi)
    mov     %r15, 56(%rsi)

    addq    $64, %rsi                # advance to next group (8 * 8 bytes)
    decq    %rcx
    jnz     .Lloop

.Lend:
    # Restore callee-saved registers
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    ret
.size sort8, .-sort8
