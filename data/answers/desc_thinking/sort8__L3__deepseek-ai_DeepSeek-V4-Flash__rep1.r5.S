    .text
    .globl sort8
    .type sort8, @function

sort8:
    # rdi = n, rsi = a
    xor %ecx, %ecx               # i = 0
    
.Louter_loop:
    cmp %rdi, %rcx
    jge .Ldone

    # Load 8 values into YMM register
    vmovdqu (%rsi, %rcx, 8), %ymm0
    
    # Extract to regular registers for sorting network
    vmovq %xmm0, %r8          # a0
    vpextrq $1, %xmm0, %r9    # a1
    vextracti128 $1, %ymm0, %xmm1
    vmovq %xmm1, %r10         # a2
    vpextrq $1, %xmm1, %r11   # a3
    
    # Extract a4-a7 from upper part
    vpermq $0x4E, %ymm0, %ymm1
    vmovq %xmm1, %r12         # a4
    vpextrq $1, %xmm1, %r13   # a5
    vextracti128 $1, %ymm1, %xmm2
    vmovq %xmm2, %r14         # a6
    vpextrq $1, %xmm2, %r15   # a7

    # Sorting network for 8 elements (compare-exchange network)
    # Using temporary registers rax, rbx
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Helper macro pattern (expanded manually)
    
    # Step 1: (0,1), (2,3), (4,5), (6,7)
    mov %r8, %rax
    mov %r9, %rbx
    cmp %rbx, %rax
    jle .L01ok
    xchg %r8, %r9
.L01ok:
    mov %r10, %rax
    mov %r11, %rbx
    cmp %rbx, %rax
    jle .L23ok
    xchg %r10, %r11
.L23ok:
    mov %r12, %rax
    mov %r13, %rbx
    cmp %rbx, %rax
    jle .L45ok
    xchg %r12, %r13
.L45ok:
    mov %r14, %rax
    mov %r15, %rbx
    cmp %rbx, %rax
    jle .L67ok
    xchg %r14, %r15
.L67ok:

    # Step 2: (0,2), (1,3), (4,6), (5,7)
    mov %r8, %rax
    mov %r10, %rbx
    cmp %rbx, %rax
    jle .L02ok
    xchg %r8, %r10
.L02ok:
    mov %r9, %rax
    mov %r11, %rbx
    cmp %rbx, %rax
    jle .L13ok
    xchg %r9, %r11
.L13ok:
    mov %r12, %rax
    mov %r14, %rbx
    cmp %rbx, %rax
    jle .L46ok
    xchg %r12, %r14
.L46ok:
    mov %r13, %rax
    mov %r15, %rbx
    cmp %rbx, %rax
    jle .L57ok
    xchg %r13, %r15
.L57ok:

    # Step 3: (0,4), (1,5), (2,6), (3,7)
    mov %r8, %rax
    mov %r12, %rbx
    cmp %rbx, %rax
    jle .L04ok
    xchg %r8, %r12
.L04ok:
    mov %r9, %rax
    mov %r13, %rbx
    cmp %rbx, %rax
    jle .L15ok
    xchg %r9, %r13
.L15ok:
    mov %r10, %rax
    mov %r14, %rbx
    cmp %rbx, %rax
    jle .L26ok
    xchg %r10, %r14
.L26ok:
    mov %r11, %rax
    mov %r15, %rbx
    cmp %rbx, %rax
    jle .L37ok
    xchg %r11, %r15
.L37ok:

    # Step 4: (1,2), (5,6)
    mov %r9, %rax
    mov %r10, %rbx
    cmp %rbx, %rax
    jle .L12ok
    xchg %r9, %r10
.L12ok:
    mov %r13, %rax
    mov %r14, %rbx
    cmp %rbx, %rax
    jle .L56ok
    xchg %r13, %r14
.L56ok:

    # Step 5: (0,1), (3,4), (2,3), (4,5)
    mov %r8, %rax
    mov %r9, %rbx
    cmp %rbx, %rax
    jle .L01bok
    xchg %r8, %r9
.L01bok:
    mov %r11, %rax
    mov %r12, %rbx
    cmp %rbx, %rax
    jle .L34ok
    xchg %r11, %r12
.L34ok:
    mov %r10, %rax
    mov %r11, %rbx
    cmp %rbx, %rax
    jle .L23bok
    xchg %r10, %r11
.L23bok:
    mov %r12, %rax
    mov %r13, %rbx
    cmp %rbx, %rax
    jle .L45bok
    xchg %r12, %r13
.L45bok:

    # Store back to memory in correct order
    mov %r8, (%rsi, %rcx, 8)
    mov %r9, 8(%rsi, %rcx, 8)
    mov %r10, 16(%rsi, %rcx, 8)
    mov %r11, 24(%rsi, %rcx, 8)
    mov %r12, 32(%rsi, %rcx, 8)
    mov %r13, 40(%rsi, %rcx, 8)
    mov %r14, 48(%rsi, %rcx, 8)
    mov %r15, 56(%rsi, %rcx, 8)

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx

    add $8, %rcx
    jmp .Louter_loop

.Ldone:
    ret
    .size sort8, .-sort8
