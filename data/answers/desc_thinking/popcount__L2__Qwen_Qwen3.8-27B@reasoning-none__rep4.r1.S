# popcount.s
# void popcount(long n, const unsigned long *a, long *counts)
# System V AMD64 ABI:
#   %rdi = n
#   %rsi = a
#   %rdx = counts

    .text
    .globl popcount
    .p2align 4

popcount:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdi, %r12        # r12 = n
    movq    %rsi, %r13        # r13 = a
    movq    %rdx, %r14        # r14 = counts

    testq   %r12, %r12
    jle     .Ldone

.Lloop:
    movq    (%r13), %rax      # load a[i]
    
    # Use the LZCNT/POPCNT approach? No, let's use the standard bit manipulation
    # that works without special instructions. Let me redo this carefully.
    # 
    # Step 1: count bits in each 2-bit group
    movq    %rax, %rcx
    shrq    $1, %rcx
    subq    %rcx, %rax        # a &= 0x5555...; sum = a - (a>>1) but wait, that's not right
    # Actually the standard algorithm is:
    #   a = a - (a >> 1) & 0x5555555555555555
    # Let me redo:
    movq    (%r13), %rax      # reload a[i] since we modified %rax
    
    movq    %rax, %rcx
    shrq    $1, %rcx
    andq    $0x5555555555555555, %rcx
    subq    %rcx, %rax        # a = a - (a >> 1 & mask) => wait, standard is:
    # Standard: a = a - ((a >> 1) & 0x5555...)
    # But a - (a>>1 & 0x55...) doesn't give pairs. Let me use the correct sequence:
    # 
    # Correct sequence for popcount of 64-bit:
    #   a = a - ((a >> 1) & 0x5555555555555555)
    #   a = (a & 0x3333333333333333) + ((a >> 2) & 0x3333333333333333)
    #   a = (a + (a >> 4)) & 0x0F0F0F0F0F0F0F0F
    #   a = a + (a >> 8)
    #   a = a + (a >> 16)
    #   a = a + (a >> 32)
    #   a &= 0x3F  (or just take low byte)
    
    movq    (%r13), %rax      # load a[i] fresh
    
    # Step 1: count bits in each 2-bit field
    movq    %rax, %rcx
    shrq    $1, %rcx
    andq    $0x5555555555555555, %rcx
    subq    %rcx, %rax
    
    # Step 2: count bits in each 4-bit field
    movq    %rax, %rcx
    andq    $0x3333333333333333, %rcx
    shrq    $2, %rax
    andq    $0x3333333333333333, %rax
    addq    %rcx, %rax
    
    # Step 3: count bits in each 8-bit field
    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    $0x0F0F0F0F0F0F0F0F, %rax
    
    # Step 4: sum all bytes
    movq    %rax, %rcx
    shrq    $8, %rcx
    addq    %rcx, %rax
    movq    %rax, %rcx
    shrq    $16, %rcx
    addq    %rcx, %rax
    movq    %rax, %rcx
    shrq    $32, %rcx
    addq    %rcx, %rax
    
    # Result is in low 7 bits of %rax (max 64)
    andq    $0x3F, %rax
    
    movq    %rax, (%r14)      # store as long
    
    addq    $8, %r13
    addq    $8, %r14
    decq    %r12
    jnz     .Lloop

.Ldone:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
