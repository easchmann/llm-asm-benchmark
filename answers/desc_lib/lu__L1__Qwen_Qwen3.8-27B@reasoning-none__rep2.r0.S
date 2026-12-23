    .file   "lu.s"
    .text
    .globl  lu
    .p2align 4
    .type   lu, @function

lu:
    mov     r12, rdi
    mov     r13, rsi
    mov     r14, rdx
    xor     rax, rax
    xor     r15, r15

.outer:
    cmp     r15, r12
    jge     .ret

    # Find pivot
    mov     r9, r12
    imul    r9, r15
    add     r9, r15
    add     r9, r13
    movsd   xmm0, [r9]
    andpd   xmm0, [rip + .LabsMask]
    movapd  xmm1, xmm0
    mov     r8, r15

    mov     rcx, r15
    inc     rcx
    cmp     rcx, r12
    jge     .found_pivot
.scan:
    mov     r9, r12
    imul    r9, rcx
    add     r9, r15
    add     r9, r13
    movsd   xmm2, [r9]
    andpd   xmm2, [rip + .LabsMask]
    comisd  xmm2, xmm1
    jbe     .next_scan
    movapd  xmm1, xmm2
    mov     r8, rcx
.next_scan:
    inc     rcx
    cmp     rcx, r12
    jl      .scan

.found_pivot:
    lea     r9, [r14 + r15*8]
    movq    [r9], r8

    mov     r9, r12
    imul    r9, r8
    add     r9, r15
    add     r9, r13
    movsd   xmm3, [r9]

    ucomisd xmm3, [rip + .LZero]
    jp      .has_pivot
    jz      .no_pivot

.no_pivot:
    test    rax, rax
    jne     .next_k
    mov     rax, r15
    inc     rax
    jmp     .next_k

.has_pivot:
    # Swap rows k and p (n doubles each)
    mov     r9, r12
    imul    r9, r15
    add     r9, r13
    mov     r10, r12
    imul    r10, r8
    add     r10, r13

    xor     rdx, rdx
    mov     rcx, r12
    test    rcx, rcx
    jz      .after_swap
.do_swap:
    movq    rsi, [r9]
    movq    rdi, [r10]
    movq    [r9], rdi
    movq    [r10], rsi
    add     r9, 8
    add     r10, 8
    inc     rdx
    cmp     rdx, rcx
    jl      .do_swap

.after_swap:
    # Get factor
    mov     r9, r12
    imul    r9, r15
    add     r9, r15
    add     r9, r13
    movsd   xmm4, [r9]

    # Scale
    mov     rcx, r15
    inc     rcx
    cmp     rcx, r12
    jge     .done_scale
.scale_col:
    mov     r9, r12
    imul    r9, rcx
    add     r9, r15
    add     r9, r13
    movsd   xmm5, [r9]
    divsd   xmm5, xmm4
    movsd   [r9], xmm5
    inc     rcx
    cmp     rcx, r12
    jl      .scale_col

.done_scale:
    # Update
    mov     rcx, r15
    inc     rcx
    cmp     rcx, r12
    jge     .next_k
.update_rows:
    mov     r9, r12
    imul    r9, rcx
    add     r9, r15
    add     r9, r13
    movsd   xmm5, [r9]

    mov     rdx, r15
    inc     rdx
    cmp     rdx, r12
    jge     .next_row
.update_cols:
    mov     r10, r12
    imul    r10, rcx
    add     r10, rdx
    add     r10, r13
    mov     r11, r12
    imul    r11, r15
    add     r11, rdx
    add     r11, r13
    movsd   xmm6, [r11]
    mulsd   xmm6, xmm5
    movsd   xmm7, [r10]
    subsd   xmm7, xmm6
    movsd   [r10], xmm7
    inc     rdx
    cmp     rdx, r12
    jl      .update_cols
.next_row:
    inc     rcx
    cmp     rcx, r12
    jl      .update_rows

.next_k:
    inc     r15
    jmp     .outer

.ret:
    ret

    .align 16
.LabsMask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF

    .align 8
.LZero:
    .double 0.0

    .size   lu, .-lu
    .section .note.GNU-stack,"",@progbits
