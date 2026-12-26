    .text
    .globl histogram
    .type histogram, @function

histogram:
    # System V calling convention:
    #   %rdi = n
    #   %rsi = data
    #   %rdx = nbins
    #   %rcx = hist

    push %rbx
    push %r12
    push %r13
    push %r14

    mov  %rdi, %r12          # r12 = n
    mov  %rdx, %r13          # r13 = nbins
    mov  %rcx, %r14          # r14 = hist (base pointer, kept constant)

    # ===== Phase 1: Zero hist[0..nbins-1] =====
    mov  %r13, %rcx
    shr  $1, %rcx            # rcx = nbins / 2 (number of 16-byte chunks)
    pxor %xmm0, %xmm0
    mov  %r14, %rax          # rax = hist (working pointer)

.Lzero16:
    testq %rcx, %rcx
    jz    .Lzero_tail
    movups %xmm0, (%rax)
    addq   $16, %rax
    decq   %rcx
    jmp    .Lzero16

.Lzero_tail:
    # If nbins was odd, zero one more 8-byte element at rax
    mov  %r13, %r11
    and  $1, %r11
    testq %r11, %r11
    jz    .Lcount
    movq  $0, (%rax)

.Lcount:
    # ===== Phase 2: Count =====
    # rsi = data pointer, r14 = hist base, r12 = n
    mov  %r12, %rcx          # rcx = n
    movq %rcx, %r10
    shr  $2, %r10            # r10 = n / 4

    testq %r10, %r10
    jz    .Lcount_tail

.Lcount_main:
    movq   (%rsi),        %rax
    movq   8(%rsi),       %r11
    movq   16(%rsi),      %r8
    movq   24(%rsi),      %r9
    incq   (%r14, %rax, 8)
    incq   (%r14, %r11, 8)
    incq   (%r14, %r8,  8)
    incq   (%r14, %r9,  8)
    addq   $32, %rsi
    decq   %r10
    jnz    .Lcount_main

.Lcount_tail:
    movq  %r12, %r10
    andq  $3, %r10          # r10 = n % 4

    testq %r10, %r10
    jz    .Ldone

.Lcount_tail_loop:
    movq   (%rsi), %rax
    incq   (%r14, %rax, 8)
    addq   $8, %rsi
    decq   %r10
    jnz    .Lcount_tail_loop

.Ldone:
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret

    .size histogram, .-histogram
