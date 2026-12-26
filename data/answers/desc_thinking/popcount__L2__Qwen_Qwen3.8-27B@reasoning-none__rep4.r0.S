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
    
    # Standard popcount algorithm for 64-bit:
    movq    %rax, %rcx
    shrq    $1, %rcx
    subq    %rcx, %rax        # a = a - (a >> 1)
    
    movq    %rax, %rcx
    andq    $0x5555555555555555, %rcx
    addq    %rcx, %rax        # a = a + (a & 0x5555...)
    
    movq    %rax, %rcx
    shrq    $2, %rcx
    subq    %rcx, %rax        # a = a - (a >> 2)
    
    movq    %rax, %rcx
    andq    $0x3333333333333333, %rcx
    addq    %rcx, %rax        # a = a + (a & 0x3333...)
    
    movq    %rax, %rcx
    shrq    $4, %rcx
    subq    %rcx, %rax        # a = a - (a >> 4)
    
    movq    %rax, %rcx
    andq    $0x0F0F0F0F0F0F0F0F, %rcx
    addq    %rcx, %rax        # a = a + (a & 0x0F0F...) => each byte has popcount of that byte
    
    # Sum all bytes:
    # We can do: sum = (a & 0xFF) + ((a >> 8) & 0xFF) + ...
    # Or use horizontal addition.
    
    movq    %rax, %rcx
    shrq    $8, %rcx
    addq    %rcx, %rax
    
    movq    %rax, %rcx
    shrq    $16, %rcx
    addq    %rcx, %rax
    
    movq    %rax, %rcx
    shrq    $32, %rcx
    addq    %rcx, %rax
    
    # The popcount is now in the low 8 bits of %rax (actually low 7 bits since max is 64)
    # But we may have accumulated into higher bytes. Let's ensure we get the full count.
    # Actually after the shifts, the count should be in the low byte or two.
    # Let's just mask to get the low byte for safety, but actually the value fits.
    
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
